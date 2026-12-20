/**
 * Self-contained integrity checks for the FAQ-on-digested research corpus.
 * A minimal mirror of `_digested/verify.mjs`: strict UTF-8, LF line endings
 * with exactly one trailing newline, and relative Markdown links and anchors
 * that resolve to a target inside the repository.
 *
 * Citation conventions this corpus accumulates:
 * - `file.md:47` — the trailing `:47` line suffix is stripped before resolving.
 * - `docs/architecture.md` — a bare path resolves from the repository root.
 * - `cordis-primer.md` — a bare link excerpted from DSH docs resolves from `docs/`.
 * - `node_modules/…` and out-of-repository paths (e.g. sibling research repos)
 *   are reported as warnings, not failures: no local check can verify them.
 * - Links into `_digested/` fail: this corpus is self-contained and must not
 *   depend on another research corpus.
 *
 * The directory has no generated catalogs or claim register, so freshness of
 * numbers and baseline-sync review stay a documented manual step (00-index.md).
 */

import { createHash } from 'node:crypto'
import {
  existsSync,
  readFileSync,
  readdirSync,
  statSync,
} from 'node:fs'
import { execFileSync } from 'node:child_process'
import {
  dirname,
  extname,
  isAbsolute,
  relative,
  resolve,
  sep,
} from 'node:path'
import { fileURLToPath } from 'node:url'

const corpusRoot = dirname(fileURLToPath(import.meta.url))
const repositoryRoot = dirname(corpusRoot)
const decoder = new TextDecoder('utf-8', { fatal: true })
// Corpus links track the upstream default branch, never a release tag or commit hash: a citation that
// carries a version stops pointing at maintained content once that version ages out, and re-pinning it
// edits every citing file on each synchronization. Edition facts belong in the sentence that states the
// verification baseline, not in the URL. Event and discussion permalinks are not content addressing:
// a commit or discussion identifier names one immutable event, so those stay allowed.
const dshExternalUrl = /^https:\/\/github\.com\/deepseek-ai\/deepseek-harness\/(?:(?:blob|tree)\/master(?:[/?#]|$)|(?:commit|discussions|issues|pull)\/)/
const dshMasterPathUrl = /^https:\/\/github\.com\/deepseek-ai\/deepseek-harness\/(blob|tree)\/master\/([^#?]+)(?:#([^?]+))?$/
const isDshRepo = (() => {
  try {
    const pkg = JSON.parse(readFileSync(resolve(repositoryRoot, 'package.json'), 'utf8'))
    return pkg?.name === '@deepseek-ai/dsh-root'
  } catch {
    return false
  }
})()
const localAbsoluteUrl = /^(?:\/(?:Users|home|var|tmp|opt|etc)\/|[A-Za-z]:\\)/
const failures = []
const warnings = []

function corpusFiles(directory, extensions = ['.md']) {
  const files = []
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = resolve(directory, entry.name)
    if (entry.isDirectory()) {
      // The corpus verifies the content it publishes. Local research scratch ignored by
      // `.gitignore` cites outside paths and private notes, so it is not a corpus artifact.
      if (isIgnored(path)) continue
      files.push(...corpusFiles(path, extensions))
    } else if (entry.isFile() && extensions.includes(extname(entry.name))) files.push(path)
  }
  return files.sort()
}

function isIgnored(path) {
  try {
    execFileSync('git', ['check-ignore', '-q', path], { cwd: corpusRoot, stdio: 'ignore' })
    return true
  } catch {
    return false
  }
}

function displayPath(path) {
  return relative(repositoryRoot, path)
}

function report(path, line, message) {
  failures.push(`${displayPath(path)}${line === undefined ? '' : `:${line}`}: ${message}`)
}

function decodeText(path) {
  try {
    return decoder.decode(readFileSync(path))
  } catch {
    report(path, undefined, 'file is not valid UTF-8')
    return undefined
  }
}

function checkFileEnding(path, source) {
  if (source.includes('\r')) report(path, undefined, 'contains CR characters; use LF line endings')
  if (!source.endsWith('\n')) {
    report(path, undefined, 'must end with one trailing newline')
  } else if (source.endsWith('\n\n')) {
    report(path, undefined, 'must end with exactly one trailing newline')
  }
}

function activeMarkdownLines(source) {
  const active = []
  let fence
  let inComment = false
  const lines = source.split('\n')

  for (let index = 0; index < lines.length; index += 1) {
    const original = lines[index]
    if (fence !== undefined) {
      const closing = original.match(/^ {0,3}(`+|~+)\s*$/)
      if (closing && closing[1][0] === fence.marker && closing[1].length >= fence.length) fence = undefined
      continue
    }

    let cursor = 0
    let line = ''
    while (cursor < original.length) {
      if (inComment) {
        const end = original.indexOf('-->', cursor)
        if (end === -1) {
          cursor = original.length
          continue
        }
        inComment = false
        cursor = end + 3
        continue
      }
      const start = original.indexOf('<!--', cursor)
      if (start === -1) {
        line += original.slice(cursor)
        break
      }
      line += original.slice(cursor, start)
      inComment = true
      cursor = start + 4
    }

    const opening = line.match(/^ {0,3}(`{3,}|~{3,})/)
    if (opening) {
      fence = { marker: opening[1][0], length: opening[1].length }
      continue
    }
    active.push({ line: index + 1, text: line })
  }
  return active
}

function maskInlineCode(line) {
  const chars = [...line]
  for (let index = 0; index < chars.length;) {
    if (chars[index] !== '`') {
      index += 1
      continue
    }
    let runEnd = index
    while (chars[runEnd] === '`') runEnd += 1
    const marker = '`'.repeat(runEnd - index)
    const closing = line.indexOf(marker, runEnd)
    if (closing === -1) {
      index = runEnd
      continue
    }
    for (let masked = index; masked < closing + marker.length; masked += 1) chars[masked] = ' '
    index = closing + marker.length
  }
  return chars.join('')
}

function markdownUrls(line) {
  const urls = []
  const source = maskInlineCode(line)

  for (let index = 0; index < source.length; index += 1) {
    if (source[index] !== '[' || (index > 0 && source[index - 1] === '\\')) continue
    let bracketDepth = 1
    let labelEnd = index + 1
    for (; labelEnd < source.length && bracketDepth > 0; labelEnd += 1) {
      if (source[labelEnd] === '\\') {
        labelEnd += 1
        continue
      }
      if (source[labelEnd] === '[') bracketDepth += 1
      if (source[labelEnd] === ']') bracketDepth -= 1
    }
    if (bracketDepth !== 0 || source[labelEnd] !== '(') continue

    let parenthesisDepth = 1
    let targetEnd = labelEnd + 1
    let inAngle = false
    for (; targetEnd < source.length && parenthesisDepth > 0; targetEnd += 1) {
      const character = source[targetEnd]
      if (character === '\\') {
        targetEnd += 1
        continue
      }
      if (character === '<' && parenthesisDepth === 1) inAngle = true
      if (character === '>' && inAngle) inAngle = false
      if (!inAngle && character === '(') parenthesisDepth += 1
      if (!inAngle && character === ')') parenthesisDepth -= 1
    }
    if (parenthesisDepth !== 0) continue

    const inside = source.slice(labelEnd + 1, targetEnd - 1).trim()
    let url
    if (inside.startsWith('<')) {
      const close = inside.indexOf('>')
      if (close !== -1) url = inside.slice(1, close)
    } else {
      const match = inside.match(/^(?:\\.|\S)+/)
      url = match?.[0]
    }
    if (url !== undefined) urls.push(url.replace(/\\([() ])/g, '$1'))
    index = targetEnd - 1
  }

  const definition = source.match(/^ {0,3}\[[^\]]+\]:\s*(?:<([^>]+)>|([^\s]+))/)
  const definitionUrl = definition?.[1] ?? definition?.[2]
  if (definitionUrl !== undefined) urls.push(definitionUrl)
  return urls
}

function isExternal(url) {
  return url.startsWith('//')
    || url.startsWith('/')
    || /^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(url)
}

function decodedPart(raw) {
  try {
    return decodeURIComponent(raw)
  } catch {
    return undefined
  }
}

function linkParts(url) {
  const hash = url.indexOf('#')
  const beforeHash = hash === -1 ? url : url.slice(0, hash)
  const rawPath = beforeHash.replace(/\?.*$/, '')
  const rawFragment = hash === -1 ? undefined : url.slice(hash + 1).replace(/\?.*$/, '')
  return {
    path: decodedPart(rawPath),
    fragment: rawFragment === undefined ? undefined : decodedPart(rawFragment),
  }
}

function renderedHeading(markdown) {
  return markdown
    .replace(/\s+#+\s*$/, '')
    .replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    .replace(/`+([^`]*)`+/g, '$1')
    .replace(/<[^>]+>/g, '')
    .replace(/[~*_]/g, '')
    .replace(/\\([\\`*_[\]{}()#+.!-])/g, '$1')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .trim()
}

function githubSlug(heading) {
  return heading.toLowerCase().replace(/[^\p{L}\p{N}_ -]/gu, '').replaceAll(' ', '-')
}

const anchorCache = new Map()

function markdownAnchors(path) {
  const cached = anchorCache.get(path)
  if (cached !== undefined) return cached
  const source = decodeText(path)
  const anchors = new Set()
  anchorCache.set(path, anchors)
  if (source === undefined) return anchors

  const occurrences = new Map()
  const lines = activeMarkdownLines(source)
  for (let index = 0; index < lines.length; index += 1) {
    const current = lines[index]
    const atx = current.text.match(/^ {0,3}#{1,6}\s+(.+?)\s*$/)
    let heading = atx?.[1]
    if (heading === undefined && index + 1 < lines.length && lines[index + 1].line === current.line + 1) {
      if (/^ {0,3}(?:=+|-+)\s*$/.test(lines[index + 1].text) && current.text.trim() !== '') heading = current.text
    }
    if (heading === undefined) continue
    const base = githubSlug(renderedHeading(heading))
    let anchor = base
    let suffix = occurrences.get(base) ?? 0
    while (anchors.has(anchor)) {
      suffix += 1
      anchor = `${base}-${suffix}`
    }
    occurrences.set(base, suffix)
    anchors.add(anchor)
  }

  for (const { text } of lines) {
    for (const match of text.matchAll(/<a\s+[^>]*\bid="([^"]+)"[^>]*>/g)) anchors.add(match[1])
  }
  return anchors
}

function pathInsideRepository(path) {
  const fromRoot = relative(repositoryRoot, path)
  return fromRoot !== '..' && !fromRoot.startsWith(`..${process.platform === 'win32' ? '\\' : '/'}`) && !isAbsolute(fromRoot)
}

function exactLineCount(absPath) {
  const raw = readFileSync(absPath, 'utf8')
  if (raw.length === 0) return 0
  return (raw.endsWith('\n') ? raw.slice(0, -1) : raw).split('\n').length
}

function checkDshMasterUrl(path, line, url) {
  if (!isDshRepo) return
  const match = dshMasterPathUrl.exec(url)
  if (match === null) return
  const kind = match[1]
  const rawTarget = decodedPart(match[2].replace(/\/+$/, ''))
  if (rawTarget === undefined || rawTarget.includes('<') || rawTarget.includes('>')) return
  if (/^_(?:digested|faq_on_digested|dsh_plugin_agent_ready_development|misc)(?:\/|$)/.test(rawTarget)) {
    report(path, line, `DSH upstream master URL must not point to local research corpus directory: ${JSON.stringify(url)}`)
    return
  }
  const rawFragment = match[3] === undefined ? undefined : decodedPart(match[3])
  const abs = resolve(repositoryRoot, rawTarget)
  if (!pathInsideRepository(abs) || !existsSync(abs)) {
    report(path, line, `DSH master link target does not exist in repo: ${JSON.stringify(url)}`)
    return
  }
  const stat = statSync(abs)
  if (kind === 'blob' && !stat.isFile()) {
    report(path, line, `DSH blob/master link targets a directory (use tree/master): ${JSON.stringify(url)}`)
    return
  }
  if (kind === 'tree' && !stat.isDirectory()) {
    report(path, line, `DSH tree/master link targets a file (use blob/master): ${JSON.stringify(url)}`)
    return
  }
  if (rawFragment === undefined || !stat.isFile()) return
  const lineMatch = /^L(\d+)(?:-L(\d+))?$/.exec(rawFragment)
  if (lineMatch !== null) {
    const total = exactLineCount(abs)
    const start = Number.parseInt(lineMatch[1], 10)
    const end = lineMatch[2] ? Number.parseInt(lineMatch[2], 10) : start
    if (start < 1 || end > total) {
      report(path, line, `DSH master link line anchor out of range (file has ${total} lines): ${JSON.stringify(url)}`)
    }
    return
  }
  if (extname(abs).toLowerCase() === '.md') {
    const anchors = markdownAnchors(abs)
    if (!anchors.has(rawFragment) && !anchors.has(rawFragment.toLowerCase())) {
      report(path, line, `DSH master link fragment does not exist on target: ${JSON.stringify(url)}`)
    }
  }
}

function checkMarkdownLinks(path, source) {
  const localRel = relative(corpusRoot, path)
  const allowDigestedMention = localRel === '00-index.md' || localRel === '00-baseline.md' || localRel === 'CORPUS-CHARTER.md'
  const isResearchNote = /(?:^|\/)research(?:-[^/]+)?\.md$/.test(localRel)
  for (const { line, text } of activeMarkdownLines(source)) {
    if (!allowDigestedMention && /(?<![a-z0-9_])_digested\//.test(text)) {
      report(path, line, 'corpus page must not reference _digested/ (even in inline code); stay self-contained')
    }
    for (const rawUrl of markdownUrls(text)) {
      // Older entries cite sources as `file.md:47`; the line suffix is a
      // citation, not part of the path, so strip it before resolving.
      const lineSuffix = rawUrl.match(/^(.+):(\d+)$/)
      const url = lineSuffix === null ? rawUrl : lineSuffix[1]
      if (localAbsoluteUrl.test(url)) {
        if (isResearchNote) {
          warnings.push(`${displayPath(path)}${line === undefined ? '' : `:${line}`}: machine-local absolute path in research note (left unverified): ${JSON.stringify(rawUrl)}`)
        } else {
          report(path, line, `link must not embed a machine-local absolute path: ${JSON.stringify(rawUrl)}`)
        }
        continue
      }
      if (isExternal(url)) {
        if (url.includes('github.com/deepseek-ai/deepseek-harness/') && !dshExternalUrl.test(url)) {
          report(path, line, `DSH link must target the default branch, not a tag or commit: ${JSON.stringify(rawUrl)}`)
        } else {
          checkDshMasterUrl(path, line, url)
        }
        continue
      }
      const parts = linkParts(url)
      if (parts.path === undefined || (url.includes('#') && parts.fragment === undefined)) {
        report(path, line, `malformed percent escape in link ${JSON.stringify(rawUrl)}`)
        continue
      }
      let target = parts.path === '' ? path : resolve(dirname(path), parts.path)
      // Bare citations like `docs/architecture.md` are repository-root-relative;
      // bare links excerpted from DSH docs (e.g. `cordis-primer.md` inside a
      // quoted architecture.md sentence) resolve against `docs/`.
      if (parts.path !== '' && !parts.path.startsWith('./') && !parts.path.startsWith('../')) {
        const fromRoot = resolve(repositoryRoot, parts.path)
        if (existsSync(fromRoot)) target = fromRoot
        else {
          const fromDocs = resolve(repositoryRoot, 'docs', parts.path)
          if (existsSync(fromDocs)) target = fromDocs
        }
      }
      if (target.split(sep).includes('_digested')) {
        report(path, line, `link must not depend on _digested/: ${JSON.stringify(rawUrl)}`)
        continue
      }
      if (target.includes(`${sep}node_modules${sep}`)) {
        warnings.push(`${displayPath(path)}${line === undefined ? '' : `:${line}`}: citation resolves into node_modules (left unverified): ${JSON.stringify(rawUrl)}`)
        continue
      }
      if (!pathInsideRepository(target)) {
        warnings.push(`${displayPath(path)}${line === undefined ? '' : `:${line}`}: citation resolves outside the repository: ${JSON.stringify(rawUrl)}`)
        continue
      }
      if (!existsSync(target) || !statSync(target).isFile()) {
        report(path, line, `relative link target does not exist: ${JSON.stringify(rawUrl)}`)
        continue
      }
      if (parts.fragment !== undefined && extname(target) === '.md') {
        const anchors = markdownAnchors(target)
        if (!anchors.has(parts.fragment)) {
          report(path, line, `relative link anchor does not exist on target: ${JSON.stringify(rawUrl)}`)
        }
      }
    }
  }
}

// Retired vocabulary: words this corpus replaced with repo-defined terms. The list lives here, not only
// in prose, so a later rewrite cannot reintroduce them without failing. `term-policy` marks the lines
// that register them; the audit log is frozen by the corpus charter and records what a round did.
// `one home per fact` (一个事实一个家) is repo vocabulary, not a coinage, so it is not listed.
const retiredTerms = [
  '五个家',
  '四个空间',
  '四空间',
  '内容家',
  '历史家',
  '状态家',
  '派生家',
  '客户端家',
  '数据家',
  '原生家',
  '持久消息家',
  '状态的家',
  '产品型插件',
  '产品 profile',
  '产品 bundle',
  '产品 project',
  '入口 profile',
]
// Ambiguous only where the corpus defines its own distribution word: the topic that does says
// `发行版` for a delivered Harness, so a second variant there reads as a third concept.
const topicRetiredTerms = new Map([['26_harness-distribution', ['DSH 发行版']]])
const termPolicyMarker = 'term-policy'
const frozenTerminology = new Set()
const retired030Patterns = [
  { pattern: /\b(?:dsh-)?tool-executor-(?:native|ptc)\b/, label: 'tool-executor-* (renamed to tool-registry-*)' },
  { pattern: /\bcordis_inspect_(?:list|query)\b/, label: 'cordis_inspect_list/query (merged into cordis_inspect)' },
  { pattern: /\bworking-directory\/change\b/, label: 'working-directory/change (replaced by workspace-root/change)' },
  { pattern: /\bdocs\/(?:module-graph|event-producer-consumer|graph-atlas)\.md\b/, label: 'retired committed graph doc' },
  { pattern: /\bdsh-tool-office\b|\boffice_(?:render|convert|recalculate)\b/, label: 'office_* tool (renamed to document_*)' },
  { pattern: /\bverify-(?:module-graph|dependency-catalog)\b/, label: 'non-existent verify-module-graph/verify-dependency-catalog gate' },
]
const svgExtraRetiredPatterns = [
  { pattern: /\b24\.9\b/, label: 'stale Node 24.9 floor (now ^24.22.3 || >=26.13.1)' },
  { pattern: /\bworking_directory\b/, label: 'deleted working_directory tool' },
  { pattern: /\btool-office\b/, label: 'renamed tool-office package (now tool-document)' },
  { pattern: /四个内置模式|四份 YAML/, label: 'stale 4-mode preset label (now 5 built-in presets incl. Chat)' },
]
const retirementNoteMarkers = [/已删/, /移除/, /退役/, /改名/, /合并/, /旧/, /原/, /历史/, /升级/, /不再/, /弃用/, /忽略/]

function checkSvgXml(path, source) {
  const trimmed = source.trim()
  if (!trimmed.startsWith('<svg') && !trimmed.startsWith('<?xml')) {
    report(path, 1, 'SVG must start with <svg or <?xml')
    return
  }
  const stack = []
  let index = 0
  while (index < source.length) {
    const open = source.indexOf('<', index)
    if (open === -1) break
    const textSlice = source.slice(index, open)
    for (let i = 0; i < textSlice.length; i += 1) {
      if (textSlice[i] === '&' && !/^&(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);/.test(textSlice.slice(i))) {
        report(path, source.slice(0, index + i).split('\n').length, 'invalid or unterminated XML entity in SVG')
        break
      }
    }
    if (source.startsWith('<!--', open)) {
      const end = source.indexOf('-->', open + 4)
      if (end === -1) { report(path, source.slice(0, open).split('\n').length, 'unterminated XML comment in SVG'); return }
      index = end + 3
      continue
    }
    if (source.startsWith('<?', open)) {
      const end = source.indexOf('?>', open + 2)
      if (end === -1) { report(path, source.slice(0, open).split('\n').length, 'unterminated XML processing instruction in SVG'); return }
      index = end + 2
      continue
    }
    const end = source.indexOf('>', open + 1)
    if (end === -1) { report(path, source.slice(0, open).split('\n').length, 'unterminated XML tag in SVG'); return }
    const tag = source.slice(open + 1, end)
    if (tag.startsWith('/')) {
      const name = tag.slice(1).trim()
      if (stack.at(-1) !== name) report(path, source.slice(0, open).split('\n').length, `closing </${name}> does not match <${stack.at(-1) ?? 'none'}>`)
      else stack.pop()
    } else if (!/\/\s*$/.test(tag)) {
      const name = tag.match(/^\s*([A-Za-z_:][A-Za-z0-9_.:-]*)/)?.[1]
      if (name !== undefined) stack.push(name)
    }
    index = end + 1
  }
  if (stack.length > 0) report(path, undefined, `unclosed SVG XML tag <${stack.at(-1)}>`)
  checkSvgVisualStandard(path, source)
}

/**
 * Enforce the White-Canvas Design System across FAQ SVGs:
 * pure #ffffff square-cornered background rect, matching width/height/viewBox,
 * role/aria-labelledby + non-empty <title>/<desc>, CJK sans-serif font stack,
 * minimum font-size >= 10, and no <script>/<foreignObject>/external href.
 */
function checkSvgVisualStandard(path, source) {
  const rootMatch = source.match(/<svg\b([^>]*)>/s)
  if (rootMatch === null) return
  const attrs = rootMatch[1]
  const widthStr = attrs.match(/\bwidth="([^"]+)"/)?.[1]
  const heightStr = attrs.match(/\bheight="([^"]+)"/)?.[1]
  const viewBoxParts = attrs.match(/\bviewBox="([^"]+)"/)?.[1]?.trim().split(/[\s,]+/).map(Number)
  if (viewBoxParts === undefined || viewBoxParts.length !== 4 || viewBoxParts.some(v => !Number.isFinite(v)) || viewBoxParts[2] <= 0 || viewBoxParts[3] <= 0) {
    report(path, 1, 'SVG visual standard: root <svg> must declare valid numeric viewBox')
    return
  }
  const [vbX, vbY, vbW, vbH] = viewBoxParts
  if (widthStr === undefined || !/^\d+(?:\.\d+)?$/.test(widthStr) || Number(widthStr) !== vbW) {
    report(path, 1, `SVG visual standard: root width (${widthStr ?? 'missing'}) must match viewBox width (${vbW})`)
  }
  if (heightStr === undefined || !/^\d+(?:\.\d+)?$/.test(heightStr) || Number(heightStr) !== vbH) {
    report(path, 1, `SVG visual standard: root height (${heightStr ?? 'missing'}) must match viewBox height (${vbH})`)
  }
  if (!/\brole="img"/.test(attrs)) {
    report(path, 1, 'SVG visual standard: root <svg> must declare role="img"')
  }
  if (!/\baria-labelledby="title desc"/.test(attrs)) {
    report(path, 1, 'SVG visual standard: root <svg> must declare aria-labelledby="title desc"')
  }
  for (const tag of ['title', 'desc']) {
    const m = source.match(new RegExp(`<${tag}\\b([^>]*)>([\\s\\S]*?)<\\/${tag}>`))
    if (m === null || !new RegExp(`\\bid=(["'])${tag}\\1`).test(m[1]) || m[2].trim() === '') {
      report(path, undefined, `SVG visual standard: non-empty <${tag} id="${tag}"> is required`)
    }
  }
  const body = source.slice(rootMatch.index + rootMatch[0].length)
  const stripped = body.replace(/<!--[\s\S]*?-->|<defs\b[\s\S]*?<\/defs>|<title\b[\s\S]*?<\/title>|<desc\b[\s\S]*?<\/desc>|<style\b[\s\S]*?<\/style>/g, '')
  const firstRect = stripped.match(/^\s*<rect\b([^>]*?)\/?>/)
  if (firstRect === null) {
    report(path, 1, 'SVG visual standard: missing full-canvas pure #ffffff background <rect> (transparent canvas forbidden)')
  } else {
    const ra = firstRect[1]
    const fill = (ra.match(/\bfill="([^"]+)"/)?.[1] ?? '').toLowerCase()
    const rx = Number(ra.match(/\brx="([^"]+)"/)?.[1] ?? 0)
    const ry = Number(ra.match(/\bry="([^"]+)"/)?.[1] ?? 0)
    const rw = ra.match(/\bwidth="([^"]+)"/)?.[1]
    const rh = ra.match(/\bheight="([^"]+)"/)?.[1]
    const rOpacity = Number(ra.match(/\b(?:fill-)?opacity="([^"]+)"/)?.[1] ?? 1)
    const rectX = Number(ra.match(/\bx="([^"]+)"/)?.[1] ?? 0)
    const rectY = Number(ra.match(/\by="([^"]+)"/)?.[1] ?? 0)
    const covers = (rw === '100%' && rh === '100%') || (Number(rw) >= vbW && Number(rh) >= vbH && rectX <= vbX && rectY <= vbY)
    if (!covers || !['#ffffff', '#fff', 'white'].includes(fill)) {
      report(path, 1, `SVG visual standard: first background <rect> must be full-canvas pure #ffffff (got fill=${fill || 'none'}, w=${rw ?? 'missing'}, h=${rh ?? 'missing'})`)
    }
    if (rx > 0 || ry > 0) {
      report(path, 1, `SVG visual standard: background <rect> must have square corners (rx/ry=0, got rx=${rx}, ry=${ry})`)
    }
    if (rOpacity < 1) {
      report(path, 1, `SVG visual standard: background <rect> must be opaque (opacity=${rOpacity})`)
    }
  }
  const ff = attrs.match(/\bfont-family="([^"]+)"/)?.[1]
    ?? source.match(/\bfont-family="([^"]+)"/)?.[1]
    ?? source.match(/font-family:\s*([^;}"]+)/)?.[1]
    ?? ''
  if (!/(?:PingFang SC|Noto Sans SC|Hiragino|Microsoft YaHei)/.test(ff)) {
    report(path, 1, `SVG visual standard: primary font-family must include CJK fallback (got ${JSON.stringify(ff.trim() || 'missing')})`)
  }
  if (/^\s*monospace\s*$/i.test(attrs.match(/\bfont-family="([^"]+)"/)?.[1] ?? '')) {
    report(path, 1, 'SVG visual standard: root <svg> must not use bare monospace font-family')
  }
  for (const m of source.matchAll(/font-size\s*(?:=\s*["']|:\s*)([0-9.]+)/g)) {
    const size = Number(m[1])
    if (size > 0 && size < 10) {
      const line = source.slice(0, m.index ?? 0).split('\n').length
      report(path, line, `SVG visual standard: font-size ${size} is below minimum 10`)
    }
  }
  if (/<(?:foreignObject|script)\b/i.test(source)) {
    report(path, undefined, 'SVG visual standard: <foreignObject> and <script> are forbidden')
  }
  if (/\b(?:xlink:)?href\s*=\s*["']https?:/i.test(source)) {
    report(path, undefined, 'SVG visual standard: external http(s) href references are forbidden')
  }
}

function checkCharterCopies() {
  const charter = resolve(corpusRoot, 'CORPUS-CHARTER.md')
  if (!existsSync(charter)) return
  const expected = createHash('sha256').update(readFileSync(charter)).digest('hex')
  for (const sibling of ['_digested', '_dsh_plugin_agent_ready_development', '_misc']) {
    const copy = resolve(repositoryRoot, sibling, 'CORPUS-CHARTER.md')
    if (!existsSync(copy)) continue
    const actual = createHash('sha256').update(readFileSync(copy)).digest('hex')
    if (actual !== expected) report(copy, undefined, 'charter copy differs from _faq_on_digested/CORPUS-CHARTER.md')
  }
}

function checkTerminology(path, source) {
  const localPath = relative(corpusRoot, path)
  if (frozenTerminology.has(localPath)) return
  const isSvg = extname(path) === '.svg'
  const retired = [...retiredTerms]
  for (const [prefix, terms] of topicRetiredTerms) {
    if (localPath.startsWith(`${prefix}${sep}`)) retired.push(...terms)
  }
  const lines = source.split('\n')
  lines.forEach((line, index) => {
    if (line.includes(termPolicyMarker)) return
    for (const term of retired) {
      if (line.includes(term)) report(path, index + 1, `retired term ${JSON.stringify(term)}`)
    }
    const window = lines.slice(Math.max(0, index - 1), index + 2).join('\n')
    for (const { pattern, label } of retired030Patterns) {
      if (pattern.test(line) && (isSvg || !retirementNoteMarkers.some(marker => marker.test(window)))) {
        report(path, index + 1, `retired 0.3.0 symbol/path without retirement marker: ${label}`)
      }
    }
    if (isSvg) {
      for (const { pattern, label } of svgExtraRetiredPatterns) {
        if (pattern.test(line)) report(path, index + 1, `stale SVG content: ${label}`)
      }
    }
  })
}

/**
 * Registration checks the charter requires but a link scan cannot express.
 *
 * `00-index.md` is the corpus's only page registry and `00-baseline.md` its only
 * baseline home, so a topic that exists on disk but is missing from either is a
 * page no reader can find and no round will re-verify. These checks make that
 * failure loud, and keep the baseline tag from spreading into citing pages,
 * where it would become a second home to update on every synchronization.
 */
const topicDirectoryPattern = /^\d+_[^/]+$/
const registrationHeading = '## 已有问题'
const baselineHeading = '## 各篇核验状态'
const baselineOwners = new Set(['00-baseline.md', 'CORPUS-CHARTER.md'])

/** Topic directories on disk, keyed by their numeric prefix. */
function topicDirectories() {
  const topics = new Map()
  for (const entry of readdirSync(corpusRoot, { withFileTypes: true })) {
    if (!entry.isDirectory() || !topicDirectoryPattern.test(entry.name)) continue
    const number = Number.parseInt(entry.name, 10)
    const path = resolve(corpusRoot, entry.name)
    if (isIgnored(path)) continue
    if (topics.has(number)) report(path, undefined, `duplicate topic number ${String(number)}`)
    topics.set(number, entry.name)
  }
  return topics
}

/** Table rows of the section that starts at `heading`, as cells without the outer pipes. */
function sectionRows(source, heading) {
  const lines = source.split('\n')
  const start = lines.indexOf(heading)
  if (start === -1) return undefined
  const rows = []
  for (let index = start + 1; index < lines.length; index += 1) {
    const line = lines[index]
    if (line.startsWith('## ')) break
    if (!line.trimStart().startsWith('|')) continue
    rows.push({ line: index + 1, text: line })
  }
  return rows
}

/** Split one table row into cells, treating a backslash-escaped pipe as content. */
function rowCells(text) {
  let body = text.trim()
  if (body.startsWith('|')) body = body.slice(1)
  if (body.endsWith('|') && !body.endsWith('\\|')) body = body.slice(0, -1)
  return body.split(/(?<!\\)\|/)
}

/** Numbers named in the first cell of a registry table, plus that row's links. */
function registryEntries(source, heading, numberPattern) {
  const rows = sectionRows(source, heading)
  if (rows === undefined) return undefined
  const entries = []
  for (const row of rows) {
    const cells = rowCells(row.text)
    const match = cells[0].trim().match(numberPattern)
    if (match === null) continue
    entries.push({
      line: row.line,
      number: Number.parseInt(match[1], 10),
      label: cells[0].trim(),
      cells: cells.map(c => c.trim()),
      urls: [...markdownUrls(maskInlineCode(row.text))],
    })
  }
  return entries
}

/**
 * Verify the two registries and the baseline's single home.
 * @param allFiles - every published Markdown file in the corpus.
 */
function checkRegistration(allFiles) {
  const indexPath = resolve(corpusRoot, '00-index.md')
  const baselinePath = resolve(corpusRoot, '00-baseline.md')
  const indexSource = decodeText(indexPath)
  const baselineSource = decodeText(baselinePath)
  if (indexSource === undefined || baselineSource === undefined) return

  const topics = topicDirectories()
  const indexEntries = registryEntries(indexSource, registrationHeading, /^(\d+)\b/)
  const baselineEntries = registryEntries(baselineSource, baselineHeading, /^(\d+)\b/)
  if (indexEntries === undefined) report(indexPath, undefined, `missing registry section: ${registrationHeading}`)
  if (baselineEntries === undefined) report(baselinePath, undefined, `missing registry section: ${baselineHeading}`)
  if (indexEntries === undefined || baselineEntries === undefined) return

  const registered = new Map()
  for (const entry of indexEntries) {
    if (registered.has(entry.number)) report(indexPath, entry.line, `duplicate registration for topic ${String(entry.number)}`)
    registered.set(entry.number, entry)
    const directory = topics.get(entry.number)
    if (directory === undefined) {
      report(indexPath, entry.line, `registered topic ${String(entry.number)} has no directory on disk`)
      continue
    }
    const targets = entry.urls.map(url => linkParts(url).path).filter(path => path !== undefined)
    for (const required of ['question.md', 'answer.md']) {
      const found = targets.some(path => path.split('/').pop() === required)
      if (!found) report(indexPath, entry.line, `topic ${String(entry.number)} registration does not link its ${required}`)
    }
  }

  const verified = new Set(baselineEntries.map(entry => entry.number))
  for (const [number, directory] of topics) {
    if (!registered.has(number)) report(resolve(corpusRoot, directory), undefined, `topic directory is not registered in 00-index.md: ${directory}`)
    if (!verified.has(number)) report(resolve(corpusRoot, directory), undefined, `topic is missing a verification row in 00-baseline.md: ${directory}`)
    for (const required of ['question.md', 'answer.md']) {
      const path = resolve(corpusRoot, directory, required)
      if (!existsSync(path)) report(resolve(corpusRoot, directory), undefined, `topic directory has no ${required}: ${directory}`)
    }
  }
  const currentBaselineTag = baselineSource.match(/\|\s*`baseline`\s*\|\s*`(dsh-v[^`]+)`/u)?.[1]
  const allowedBaselineStatuses = new Set(['reverified', 'carried', 'unrecorded'])
  for (const entry of baselineEntries) {
    if (!topics.has(entry.number)) report(baselinePath, entry.line, `verification row names a missing topic: ${String(entry.number)}`)
    const verifiedCell = entry.cells[1]?.replace(/^`+|`+$/g, '').trim()
    // Support both 4-column (篇|verifiedAt|status|说明) and 5-column (篇|role|verifiedAt|status|说明) tables.
    const hasRoleColumn = entry.cells.length >= 5
    const verifiedTag = (hasRoleColumn ? entry.cells[2] : verifiedCell)?.replace(/^`+|`+$/g, '').trim()
    const status = (hasRoleColumn ? entry.cells[3] : entry.cells[2])?.replace(/^`+|`+$/g, '').trim()
    if (!allowedBaselineStatuses.has(status)) {
      report(baselinePath, entry.line, `invalid verification status ${JSON.stringify(status)} for topic ${String(entry.number)}`)
    }
    if (status === 'reverified' && currentBaselineTag !== undefined && verifiedTag !== currentBaselineTag) {
      report(baselinePath, entry.line, `topic ${String(entry.number)} is marked reverified at ${JSON.stringify(verifiedTag)}, which differs from current baseline ${JSON.stringify(currentBaselineTag)}; mark carried or reverify`)
    }
  }

  // Orphan pages: a page inside a topic directory must be reachable from some other page.
  const linked = new Set()
  for (const path of allFiles) {
    const source = decodeText(path)
    if (source === undefined) continue
    for (const { text } of activeMarkdownLines(source)) {
      for (const rawUrl of markdownUrls(text)) {
        if (isExternal(rawUrl)) continue
        const parts = linkParts(rawUrl)
        if (parts.path === undefined || parts.path === '') continue
        linked.add(resolve(dirname(path), parts.path))
      }
    }
  }
  for (const path of allFiles) {
    const local = relative(corpusRoot, path).split(sep)
    if (local.length < 2 || !topicDirectoryPattern.test(local[0])) continue
    if (path === indexPath || path === baselinePath) continue
    if (!linked.has(path)) report(path, undefined, 'orphan page: no other corpus file links to it')
  }

  // Table columns: a row with extra or missing cells silently moves content out of view.
  for (const path of allFiles) {
    const source = decodeText(path)
    if (source === undefined) continue
    const lines = source.split('\n')
    let fenced = false
    for (let index = 0; index < lines.length; index += 1) {
      const line = lines[index]
      if (line.trimStart().startsWith('```')) {
        fenced = !fenced
        continue
      }
      if (fenced) continue
      const next = lines[index + 1]
      if (!line.trimStart().startsWith('|') || next === undefined) continue
      if (!/^\s*\|[\s:|-]+\|\s*$/u.test(next)) continue
      const width = rowCells(line).length
      let row = index + 2
      while (row < lines.length && lines[row].trimStart().startsWith('|')) {
        const cells = rowCells(lines[row]).length
        if (cells !== width) report(path, row + 1, `table row has ${String(cells)} cell(s); header has ${String(width)}`)
        row += 1
      }
    }
  }

  // The baseline tag has exactly one home; citing pages must not restate it or inline rc-delta narration.
  const baselineTag = /\bdsh-v\d+\.\d+/u
  const rcDeltaNarration = /\b0\.[23]\.\d+-(?:rc|alpha)\.\d+\s*起/u
  for (const path of allFiles) {
    if (baselineOwners.has(relative(corpusRoot, path))) continue
    const source = decodeText(path)
    if (source === undefined) continue
    source.split('\n').forEach((line, index) => {
      if (baselineTag.test(line)) report(path, index + 1, 'current baseline tag belongs in 00-baseline.md only')
      if (rcDeltaNarration.test(line)) report(path, index + 1, 'inline RC delta narration belongs in 00-baseline.md, not citing pages')
    })
  }
}

const files = corpusFiles(corpusRoot)
let markdownCount = 0

for (const path of files) {
  const source = decodeText(path)
  if (source === undefined) continue
  markdownCount += 1
  checkFileEnding(path, source)
  checkMarkdownLinks(path, source)
  checkTerminology(path, source)
}
// Figure labels are prose too: a renamed concept must not survive in an SVG caption.
for (const path of corpusFiles(corpusRoot, ['.svg'])) {
  const source = decodeText(path)
  if (source !== undefined) {
    checkFileEnding(path, source)
    checkSvgXml(path, source)
    checkTerminology(path, source)
  }
}

checkRegistration(files)
checkCharterCopies()

if (failures.length > 0) {
  console.error(`_faq_on_digested verification failed with ${failures.length} problem(s):`)
  for (const failure of failures) console.error(`  ${failure}`)
  process.exitCode = 1
} else {
  console.log(`_faq_on_digested verification passed: ${markdownCount} Markdown files; links, anchors and terminology resolve; registries, baseline home, orphan pages and table columns are consistent.`)
}
if (warnings.length > 0) {
  console.error(`${warnings.length} citation(s) resolve outside the repository (left unverified):`)
  for (const warning of warnings) console.error(`  ${warning}`)
}
