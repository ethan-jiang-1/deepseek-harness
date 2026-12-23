/** `findLog` walk memo: shared concurrent walks, absent answers, and immediate visibility after materialization. */

import { Context } from '@deepseek-ai/cordis'
import { SESSION_FORMAT_VERSION, type SessionId, SessionSeq } from '@deepseek-ai/dsh-session'
import type { SessionHeader, SessionPersistence, SessionPersistenceSnapshot } from '@deepseek-ai/dsh-session-persistence'
import { cp, mkdir, mkdtemp, readdir, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { brandString } from '@deepseek-ai/dsh-brand'
import * as JsonlSessionPersistence from '../src/index.ts'

const contexts: Context[] = []
const roots: string[] = []

afterEach(async () => {
  vi.useRealTimers()
  for (const ctx of contexts.splice(0)) await ctx.fiber.dispose()
  for (const dir of roots.splice(0)) await rm(dir, { recursive: true, force: true })
})

function meta(id: string, cwd = '/work'): SessionHeader {
  return { version: SESSION_FORMAT_VERSION, id: brandString<SessionId>(id), createdAt: 1_000, cwd, isSeeded: false }
}

async function mount(root: string): Promise<SessionPersistence> {
  const ctx = new Context()
  contexts.push(ctx)
  await ctx.plugin(JsonlSessionPersistence, { root, compression: 'none' })
  return ctx.sessionPersistence
}

/**
 * `close()` resolution precedes the materialization's directory visibility by a
 * few milliseconds (the fsync'd publication finishes asynchronously), so poll
 * the way production clients do instead of assuming immediate visibility.
 */
async function statVisible(persistence: SessionPersistence, id: SessionId): Promise<SessionPersistenceSnapshot> {
  const deadline = Date.now() + 2_000
  for (;;) {
    const snapshot = await persistence.stat(id)
    if (snapshot !== undefined) return snapshot
    if (Date.now() > deadline) throw new Error(`session "${id}" did not materialize within 2s`)
    await new Promise(resolve => setTimeout(resolve, 10))
  }
}

/** Create one materialized session so the root carries exactly one project group. */
async function seedSession(persistence: SessionPersistence, id: string): Promise<void> {
  const handle = await persistence.create(meta(id))
  await handle.append([{ type: 'turn/start', seq: SessionSeq(0), time: 1, data: { turn: 1 } }])
  await handle.close()
  await statVisible(persistence, meta(id).id)
}

async function freshRoot(): Promise<string> {
  const root = await mkdtemp(join(tmpdir(), 'dsh-jsonl-walk-memo-'))
  roots.push(root)
  return root
}

describe('findLog walk memo', () => {
  it('sees a session materialized right after answering absent for its id', async () => {
    const persistence = await mount(await freshRoot())
    const header = meta('memo-visible')
    await expect(persistence.stat(header.id)).resolves.toBeUndefined()
    const handle = await persistence.create(header)
    await handle.append([{ type: 'turn/start', seq: SessionSeq(0), time: 1, data: { turn: 1 } }])
    await handle.close()
    // The absent answer above is memoized; materialization must clear it.
    await expect(statVisible(persistence, header.id)).resolves.toBeDefined()
  })

  it('serves concurrent same-id lookups consistently', async () => {
    const persistence = await mount(await freshRoot())
    await seedSession(persistence, 'memo-shared')
    const header = meta('memo-shared')
    const [a, b, c] = await Promise.all([
      persistence.stat(header.id),
      persistence.stat(header.id),
      persistence.stat(header.id),
    ])
    expect(a?.header.id).toBe(header.id)
    expect(b?.header.id).toBe(header.id)
    expect(c?.header.id).toBe(header.id)
  })

  it('answers absent for ids that never materialize while staying correct for existing ones', async () => {
    const persistence = await mount(await freshRoot())
    await seedSession(persistence, 'memo-present')
    const missing = meta('memo-missing')
    await Promise.all([
      expect(persistence.stat(missing.id)).resolves.toBeUndefined(),
      expect(persistence.stat(missing.id)).resolves.toBeUndefined(),
    ])
    await expect(persistence.stat(meta('memo-present').id)).resolves.toBeDefined()
  })

  it('skips absent projects inside the memo window and walks fresh once it expires', async () => {
    vi.useFakeTimers({ toFake: ['Date'] })
    try {
      const persistence = await mount(await freshRoot())
      await seedSession(persistence, 'memo-ttl')
      const missing = meta('memo-ttl-missing')
      const t0 = Date.now()
      await expect(persistence.stat(missing.id)).resolves.toBeUndefined()
      // Inside the window the repeat answer comes from the memo.
      await expect(persistence.stat(missing.id)).resolves.toBeUndefined()
      // Past the window the walk probes the filesystem again.
      vi.setSystemTime(t0 + 400)
      await expect(persistence.stat(missing.id)).resolves.toBeUndefined()
      await expect(statVisible(persistence, meta('memo-ttl').id)).resolves.toBeDefined()
    } finally {
      vi.useRealTimers()
    }
  })

  it('resets the absent memo at its size cap while answers stay correct', { timeout: 20_000 }, async () => {
    vi.useFakeTimers({ toFake: ['Date'] })
    try {
      const persistence = await mount(await freshRoot())
      await seedSession(persistence, 'memo-cap')
      // Frozen time keeps entries unexpired, so the cap forces the reset path.
      // The root has one project group, so each absent id records one entry.
      for (let i = 0; i < 4_100; i += 1) {
        await expect(persistence.stat(meta(`memo-cap-${i}`).id)).resolves.toBeUndefined()
      }
      await expect(statVisible(persistence, meta('memo-cap').id)).resolves.toBeDefined()
      await expect(persistence.stat(meta('memo-cap-4_099').id)).resolves.toBeUndefined()
    } finally {
      vi.useRealTimers()
    }
  })

  it('aborts only the waiting caller and leaves the shared walk intact', async () => {
    const root = await freshRoot()
    const persistence = await mount(root)
    // A wide root keeps the shared walk grinding through hundreds of fs ops.
    // One listing first completes (and caches) the root encoding check, so the
    // aborted call below reaches findLog within microtasks instead of waiting
    // on the listing traversal — the abort then lands mid-walk, not on stat's
    // pre-findLog guard.
    await persistence.list()
    await Promise.all(Array.from({ length: 300 }, (_, i) => mkdir(join(root, `--grp-${i}--`))))
    const controller = new AbortController()
    const pending = persistence.stat(meta('memo-abort').id, { signal: controller.signal })
    await new Promise(resolve => setTimeout(resolve, 0))
    controller.abort()
    await expect(pending).rejects.toThrow()
    // A clean caller joins the in-flight walk (or starts a fresh one) and the
    // answer stays the ordinary absent result.
    await expect(persistence.stat(meta('memo-abort').id)).resolves.toBeUndefined()

    // A non-Error reason exercises the String() coercion branch on the reject
    // path; a fresh id keeps this walk long enough to still be in flight.
    const second = new AbortController()
    const pending2 = persistence.stat(meta('memo-abort-2').id, { signal: second.signal })
    await new Promise(resolve => setTimeout(resolve, 0))
    second.abort('walk-abandoned-by-test')
    await expect(pending2).rejects.toThrow()
  })

  it('prunes expired entries at the cap before resorting to a reset', { timeout: 20_000 }, async () => {
    vi.useFakeTimers({ toFake: ['Date'] })
    try {
      const persistence = await mount(await freshRoot())
      await seedSession(persistence, 'memo-prune')
      // First batch: entries that will be expired by the time the cap hits.
      for (let i = 0; i < 2_500; i += 1) {
        await expect(persistence.stat(meta(`memo-prune-a-${i}`).id)).resolves.toBeUndefined()
      }
      vi.setSystemTime(Date.now() + 400)
      // Second batch crosses the cap while only the first batch is expired:
      // the prune must drop the expired half and keep the memo (no reset).
      for (let i = 0; i < 2_500; i += 1) {
        await expect(persistence.stat(meta(`memo-prune-b-${i}`).id)).resolves.toBeUndefined()
      }
      await expect(statVisible(persistence, meta('memo-prune').id)).resolves.toBeDefined()
      await expect(persistence.stat(meta('memo-prune-a-0').id)).resolves.toBeUndefined()
    } finally {
      vi.useRealTimers()
    }
  })

  it('reports duplicate ids across project directories once the absent memo expires', async () => {
    vi.useFakeTimers({ toFake: ['Date'] })
    try {
      const root = await freshRoot()
      const persistence = await mount(root)
      const header = meta('memo-duplicate', '/work')
      const handle = await persistence.create(header)
      await handle.append([{ type: 'turn/start', seq: SessionSeq(0), time: 1, data: { turn: 1 } }])
      await handle.close()
      await statVisible(persistence, header.id)
      // A first walk memoizes the other groups as absent for this id; that is
      // the documented blind window, so age past it before creating the copy.
      vi.setSystemTime(Date.now() + 400)
      const groups = await readdir(root)
      expect(groups).toHaveLength(1)
      const sessionDir = (await readdir(join(root, groups[0]!)))[0]!
      const second = join(root, '--work2--')
      await mkdir(second)
      await cp(join(root, groups[0]!, sessionDir), join(second, sessionDir), { recursive: true })
      // The hinted lookup resolves the first copy (documented blind window); the
      // listing traversal flags the physically copied log as corrupt at header read.
      await expect(persistence.stat(header.id)).resolves.toBeDefined()
      await expect(persistence.list()).rejects.toThrow(/corrupt session log/)
    } finally {
      vi.useRealTimers()
    }
  })
})

describe('findLog hinted fast path', () => {
  it('resolves a listed id through its hinted project group', async () => {
    const persistence = await mount(await freshRoot())
    await seedSession(persistence, 'hint-hit')
    await persistence.list()
    await expect(persistence.stat(meta('hint-hit').id)).resolves.toBeDefined()
  })

  it('falls back to the full traversal when the hinted location misses', async () => {
    const root = await freshRoot()
    const persistence = await mount(root)
    await seedSession(persistence, 'hint-gone')
    await persistence.list()
    const groups = await readdir(root)
    expect(groups).toHaveLength(1)
    const sessionDir = (await readdir(join(root, groups[0]!)))[0]!
    // External removal of the materialized directory invalidates the hint.
    // Sessions are pinned to their group by the header cwd (assertStoredIdentity),
    // so a hint miss means the session is gone, not "somewhere else".
    await rm(join(root, groups[0]!, sessionDir), { recursive: true, force: true })
    // The stale hint misses, and the fallback traversal answers absent for the removed session.
    await expect(persistence.stat(meta('hint-gone').id)).resolves.toBeUndefined()
  })

  it('rejects duplicated ids on the listing traversal while lookups resolve the hinted copy', async () => {
    const root = await freshRoot()
    const persistence = await mount(root)
    const header = meta('hint-duplicate', '/work')
    const handle = await persistence.create(header)
    await handle.append([{ type: 'turn/start', seq: SessionSeq(0), time: 1, data: { turn: 1 } }])
    await handle.close()
    await statVisible(persistence, header.id)
    const groups = await readdir(root)
    expect(groups).toHaveLength(1)
    const sessionDir = (await readdir(join(root, groups[0]!)))[0]!
    const second = join(root, '--work2--')
    await mkdir(second)
    await cp(join(root, groups[0]!, sessionDir), join(second, sessionDir), { recursive: true })
    // The hinted lookup resolves the first copy (documented blind window); the
    // listing traversal flags the physically copied log as corrupt at header read.
    await expect(persistence.stat(header.id)).resolves.toBeDefined()
    await expect(persistence.list()).rejects.toThrow(/corrupt session log/)
  })
})
