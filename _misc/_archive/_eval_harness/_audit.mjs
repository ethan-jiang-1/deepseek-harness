// 本目录六份文档的自审脚本。用法：node _misc/_eval_harness/_audit.mjs（任意工作目录均可）
// 覆盖：链接/锚点、维度栏目与探针、封顶规则（正文↔附录、轴与档位写法、附录分组）、00-index 计数、
// 22 卡片栏位与验收红线、例证段数量、外链数量、引号一致性、旧标签残留、粗细两份的分工、文件规范。
import { readFileSync, existsSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const dir = dirname(fileURLToPath(import.meta.url))
const files = ['00-index.md', '01-evaluate-development-harness-coarse.md', '02-evaluate-development-harness-fine.md', '11-evaluate-runtime-harness-coarse.md', '12-evaluate-runtime-harness-fine.md', '21-from-gaps-to-plan-coarse.md', '22-from-gaps-to-plan-fine.md']
const rd = (f) => readFileSync(resolve(dir, f), 'utf8')
/** 中英对照注释：术语后紧跟的（English）。 */
const G = '(?:（[^）]*）)?'
const gloss = (src, flags = '') => new RegExp(src.replaceAll('~', G), flags)
const slug = (h) => h.toLowerCase().trim().replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/ /g, '-')

let fails = 0
const check = (name, ok, detail = '') => {
  console.log(`${ok ? '  ok  ' : '  FAIL'} ${name}${detail ? ' — ' + detail : ''}`)
  if (!ok) fails++
}

/** 维度正文按标题切块。 */
const dimensions = (file, level, idPattern) => {
  const out = {}
  let cur = null
  for (const line of rd(file).split('\n')) {
    const heading = new RegExp(`^#{${level}} (${idPattern}) `).exec(line)
    if (heading) { cur = heading[1]; out[cur] = []; continue }
    if (new RegExp(`^#{1,${level}} `).test(line)) { cur = null; continue }
    if (cur) out[cur].push(line)
  }
  return out
}

/** 一个维度块里的封顶规则行。 */
const capsOf = (lines) => {
  const start = lines.findIndex((l) => gloss('^\\*\\*封顶规则~\\*\\*').test(l))
  const caps = []
  for (let i = start + 1; start >= 0 && i < lines.length; i++) {
    if (lines[i].startsWith('- ')) caps.push(lines[i])
    else if (lines[i].trim() !== '') break
  }
  return caps
}

// —— 链接与锚点 ——
{
  const anchorsOf = (t) => new Set(t.split('\n').flatMap((l) => {
    const m = /^(#{1,6})\s+(.*)$/.exec(l)
    return m ? [slug(m[2])] : []
  }))
  const cache = new Map()
  const get = (p) => { if (!cache.has(p)) cache.set(p, readFileSync(resolve(dir, p), 'utf8')); return cache.get(p) }
  let bad = 0, total = 0
  for (const f of files) {
    const own = anchorsOf(get(f))
    for (const link of [...get(f).matchAll(/\]\(([^)]+)\)/g)].map((m) => m[1])) {
      total++
      if (/^https?:/.test(link)) continue
      const [path, fragment] = link.split('#')
      const target = path ? resolve(dir, dirname(f), path) : resolve(dir, f)
      if (!existsSync(target)) { console.log(`       失效文件 ${f} → ${link}`); bad++; continue }
      const anchorSet = target === resolve(dir, f) ? own : anchorsOf(get(target))
      if (fragment && !anchorSet.has(fragment)) { console.log(`       失效锚点 ${f} → ${link}`); bad++ }
    }
  }
  check(`链接与锚点（${total} 条）`, bad === 0)
}

// —— 01 / 02 维度与封顶 ——
for (const [file, level, idPattern, expected] of [
  ['02-evaluate-development-harness-fine.md', 4, '(?:KN|CP|EV|ST|MT)\\d+', 17],
  ['12-evaluate-runtime-harness-fine.md', 3, 'RT\\d+', 11],
]) {
  const tag = file.slice(0, 2)
  const dims = dimensions(file, level, idPattern)
  const ids = Object.keys(dims)
  check(`${tag} 维度数 = ${expected}`, ids.length === expected, ids.length !== expected ? `实为 ${ids.length}` : '')

  const required = ['一句话', '探针', '覆盖面', '约束力', '封顶规则', '常见伪证', '走形症状'].map((n) => gloss(`\\*\\*${n}~\\*\\*`))
  const missing = ids.filter((id) => required.some((r) => !r.test(dims[id].join('\n'))))
  check(`${tag} 每维栏目齐备`, missing.length === 0, missing.join(' '))

  for (const id of ids) {
    const nums = dims[id].filter((l) => /^\| PB\d /.test(l)).map((l) => Number(/^\| PB(\d+)/.exec(l)[1]))
    check(`${id} 探针编号连续唯一`, nums.join(',') === nums.map((_, i) => i + 1).join(','), `实为 ${nums.join(',')}`)
  }
  const thin = ids.filter((id) => dims[id].filter((l) => /^\| PB\d /.test(l)).length < 5)
  check(`${tag} 每维 ≥5 个探针`, thin.length === 0, thin.join(' '))

  const appendix = {}
  for (const line of rd(file).split('\n')) {
    const m = new RegExp(`^\\| (${idPattern}) \\|`).exec(line)
    if (m) (appendix[m[1]] ??= []).push(line)
  }
  const body = Object.fromEntries(ids.map((id) => [id, capsOf(dims[id])]))
  const pairs = (ls, kind) => ls.flatMap((l) => [...l.matchAll(kind === 'body' ? gloss('(覆盖面|约束力)~封顶~\\s*([0-3])', 'g') : gloss('(覆盖面|约束力)~\\s*([0-3])', 'g'))].map((m) => `${m[1]}${m[2]}`)).sort()
  const mismatch = ids.filter((id) => pairs(body[id], 'body').join(',') !== pairs(appendix[id] ?? [], 'appendix').join(','))
  check(`${tag} 封顶正文=附录（${ids.reduce((n, id) => n + body[id].length, 0)} 条，轴与档位逐条一致）`, mismatch.length === 0,
    mismatch.slice(0, 2).map((id) => `${id}: 正文[${pairs(body[id], 'body').join(',')}] 附录[${pairs(appendix[id] ?? [], 'appendix').join(',')}]`).join(' | '))

  const axisless = ids.flatMap((id) => body[id].filter((c) => !gloss('(覆盖面|约束力)~封顶~ [0-3]').test(c)).map((c) => `${id}: ${c.slice(0, 40)}`))
  check(`${tag} 每条封顶都写明轴与档位`, axisless.length === 0, axisless.slice(0, 3).join(' | '))

  const seq = [...rd(file).matchAll(new RegExp(`^\\| (${idPattern}) \\|`, 'gm'))].map((m) => m[1])
  const seen = [...new Set(seq)]
  const grouped = seq.every((id, i) => i === 0 || seq[i - 1] === id || seen.indexOf(id) === seen.indexOf(seq[i - 1]) + 1)
  check(`${tag} 附录按维度连续分组`, grouped)
}

// —— 维度编号 ↔ 名称 对应（防止改名或搬运时张冠李戴）——
{
  const canonical = {}
  for (const [file, level, idPattern] of [
    ['02-evaluate-development-harness-fine.md', 4, '(?:KN|CP|EV|ST|MT)\\d+'],
    ['12-evaluate-runtime-harness-fine.md', 3, 'RT\\d+'],
  ]) {
    for (const m of rd(file).matchAll(new RegExp(`^#{${level}} (${idPattern}) (.+?) · `, 'gm'))) canonical[m[1]] = m[2].trim()
  }
  const variantToTokens = new Map()
  for (const [tok, name] of Object.entries(canonical)) {
    const parts = name.split('与')
    const full = name.replace(/\s/g, '')
    const variants = new Set([full])
    for (let i = 1; i < parts.length; i++) variants.add(parts.slice(i).join('与').replace(/\s/g, ''))
    for (const v of variants) {
      if (v !== full && v.length < 3) continue
      variantToTokens.set(v, [...(variantToTokens.get(v) ?? []), tok])
    }
  }
  const variants = [...variantToTokens.keys()].sort((a, b) => b.length - a.length)
  const mismatches = []
  for (const f of files) {
    for (const m of rd(f).matchAll(/\b((?:KN|CP|EV|ST|MT|RT)\d+)[\s`*]*([\u4e00-\u9fa5]{2,})/g)) {
      const [, tok, run] = m
      for (const v of variants) {
        if (!run.startsWith(v)) continue
        const owners = [...new Set(variantToTokens.get(v))]
        if (owners.length === 1 && owners[0] !== tok) mismatches.push(`${f}: ${tok} → ${v}（属 ${owners[0]}）`)
        break
      }
    }
  }
  check(`维度编号与名称对应（${Object.keys(canonical).length} 维）`, mismatches.length === 0, mismatches.slice(0, 3).join(' | '))
}

// —— 22 卡片 ——
{
  const lines = rd('22-from-gaps-to-plan-fine.md').split('\n')
  const cards = []
  for (let i = 0; i < lines.length; i++) {
    const heading = /^#{3,4} ((?:KN|CP|EV|ST|MT)\d+|RT\d+) .*处置卡/.exec(lines[i])
    if (!heading) continue
    const body = []
    for (let j = i + 1; j < lines.length && !/^#{3,4} /.test(lines[j]); j++) body.push(lines[j])
    cards.push({ id: heading[1], body })
  }
  {
    const want = new Set()
    for (const f of ['02-evaluate-development-harness-fine.md', '12-evaluate-runtime-harness-fine.md'])
      for (const m of rd(f).matchAll(/^#{3,4} ((?:KN|CP|EV|ST|MT|RT)\d+) /gm)) want.add(m[1])
    const got = new Set(cards.map((c) => c.id))
    const missing = [...want].filter((x) => !got.has(x))
    const extra = [...got].filter((x) => !want.has(x))
    check(`22 卡片集合 = 维度集合（${want.size} 维）`, missing.length === 0 && extra.length === 0 && cards.length === got.size,
      `缺 ${missing.join(',') || '—'} / 多 ${extra.join(',') || '—'}`)
  }

  const devSections = ['什么时候才值得做', '最小形态', '做法', '验收红线', '一次负例控制', '成本', '它不买什么', '学走形的样子']
  const devOptional = new Set(['不必照搬的'])
  const sectionNames = (b) => b.flatMap((l) => { const m = /^\*\*([^*。]+)。\*\*/.exec(l); return m ? [m[1].replace(/（[^）]*）/g, '')] : [] })
  const badShape = cards.filter((c) => {
    const names = sectionNames(c.body)
    if (!/^(?:KN|CP|EV|ST|MT)/.test(c.id)) return names.length < 6
    return names.filter((n) => !devOptional.has(n)).join(',') !== devSections.join(',')
  })
  check('22 卡片栏位一致（开发卡八栏按序，另可带"不必照搬的"）', badShape.length === 0,
    badShape.map((c) => `${c.id}[${sectionNames(c.body).join(',')}]`).slice(0, 2).join(' | '))

  const withoutNegativeControl = cards.filter((c) => !gloss('\\*\\*一次负例控制~。\\*\\*').test(c.body.join('\n')))
  check('22 每张卡都有负例控制', withoutNegativeControl.length === 0, withoutNegativeControl.map((c) => c.id).join(' '))

  const redLines = (b) => {
    const start = b.findIndex((l) => gloss('^\\*\\*验收红线~。\\*\\*').test(l))
    let n = 0
    for (let i = start + 1; start >= 0 && i < b.length; i++) {
      if (b[i].startsWith('- ')) n++
      else if (/^\*\*/.test(b[i])) break
    }
    return n
  }
  const thinRed = cards.filter((c) => redLines(c.body) < 2)
  check('22 每张卡 ≥2 条验收红线', thinRed.length === 0, thinRed.map((c) => c.id).join(' '))
}

// —— 文档级约定 ——
{
  const text = (f) => rd(f)
  const exemplars = (text('02-evaluate-development-harness-fine.md').match(gloss('^\\*\\*例证~\\*\\*', 'gm')) ?? []).length
  check('02 例证段 ≥7 条', exemplars >= 7, `实为 ${exemplars}`)

  for (const [f, min] of [['01-evaluate-development-harness-coarse.md', 10], ['11-evaluate-runtime-harness-coarse.md', 10]]) {
    const start = text(f).search(gloss('^## 附录 B · 常见伪证~清单', 'm'))
    const rows = start < 0 ? 0 : (text(f).slice(start).match(/^\| "/gm) ?? []).length
    check(`${f.slice(0, 2)} 附录 B 伪证清单 ≥${min} 句`, rows >= min, `实为 ${rows}`)
  }

  const external = files.reduce((n, f) => n + (text(f).match(/https?:\/\//g) ?? []).length, 0)
  check('外部链接恰为 1 条（01 §1 的原文引文）', external === 1, `实为 ${external}`)

  const curly = files.reduce((n, f) => n + (text(f).match(/[“”]/g) ?? []).length, 0)
  check('无弯引号（与全文直引号一致）', curly === 0, `实为 ${curly}`)

  // 「标识符约定」一节按设计引用旧形态（说明为什么不用），检查时跳过该节
  const withoutConvention = (t) => {
    const start = t.indexOf('### 标识符约定（token）')
    if (start < 0) return t
    const end = t.indexOf('\n---\n', start)
    return t.slice(0, start) + (end < 0 ? '' : t.slice(end))
  }
  const scan = files.map((f) => [f, withoutConvention(text(f))])
  const staleWords = ['A 层', 'B 层', 'C 层'].filter((s) => scan.some(([, t]) => t.includes(s)))
  // 旧 token 形态：单字母+数字（A1/B2/C3/D4/E5/R6/L7/M8/P9/X1/G2），新方案一律两字母+数字
  const legacyPatterns = [/\b[A-E]\d\b/, /\bP\d\b/, /\bX\d\b/, /\bG\d\b/, /\b[LM]\d\b/, /\bR\d+\b/]
  const legacy = []
  for (const [f, body] of scan) for (const re of legacyPatterns) {
    const m = body.match(new RegExp(re.source, 'g'))
    if (m) legacy.push(`${f}: ${[...new Set(m)].join(',')}`)
  }
  const knownPrefixes = new Set(['KN','CP','EV','ST','MT','RT','PB','LX','EL','IG','MG','AQ','FAQ','ISO','UTF','SHA','HTTP','JSON','GB','MB','KB','TB','MS','DSH'])
  const unknown = new Map()
  for (const [, body] of scan) for (const m of body.matchAll(/\b([A-Z]{2,4})(\d{1,3})\b/g)) {
    if (!knownPrefixes.has(m[1])) unknown.set(m[1], (unknown.get(m[1]) ?? 0) + 1)
  }
  check('正文 token 前缀都已登记', unknown.size === 0, [...unknown].map(([k, v]) => `${k}×${v}`).join(', '))
  check('无旧标签残留', staleWords.length === 0 && legacy.length === 0, [...staleWords, ...legacy].slice(0, 3).join(' | '))

  // 每张 Markdown 表的表头、分隔行与数据行列数必须一致
  const tableProblems = []
  for (const f of files) {
    const lines = text(f).split('\n')
    const cells = (l) => l.split('|').length - 2
    for (let i = 0; i + 1 < lines.length; i++) {
      if (!/^\|/.test(lines[i]) || !/^\|[\s:|-]+\|$/.test(lines[i + 1])) continue
      const width = cells(lines[i])
      if (cells(lines[i + 1]) !== width) tableProblems.push(`${f}:${i + 2} 分隔行列数 ${cells(lines[i + 1])} ≠ 表头 ${width}`)
      for (let j = i + 2; j < lines.length && /^\|/.test(lines[j]); j++) {
        if (cells(lines[j]) !== width) tableProblems.push(`${f}:${j + 1} 数据行列数 ${cells(lines[j])} ≠ 表头 ${width}`)
      }
    }
  }
  check('所有表格列数一致', tableProblems.length === 0, tableProblems.slice(0, 5).join(' | '))

  const badEnding = files.filter((f) => !text(f).endsWith('\n') || text(f).endsWith('\n\n'))
  check('每份文件恰好一个结尾换行', badEnding.length === 0, badEnding.join(' '))

  const trailing = files.filter((f) => text(f).split('\n').some((l) => /[ \t]+$/.test(l)))
  check('无行尾空白', trailing.length === 0, trailing.join(' '))

  const doubleRule = files.filter((f) => /^---\n\n---$/m.test(text(f)))
  check('无连续两条分隔线', doubleRule.length === 0, doubleRule.join(' '))

  // 代码块里的 Markdown 链接不会渲染，读者只能看到原文
  const fencedLinks = []
  for (const f of files) {
    let fenced = false
    text(f).split('\n').forEach((l, i) => {
      if (l.startsWith('```')) { fenced = !fenced; return }
      if (fenced && /\]\([^)]+\)/.test(l)) fencedLinks.push(`${f}:${i + 1}`)
    })
  }
  check('代码块内无 Markdown 链接', fencedLinks.length === 0, fencedLinks.slice(0, 3).join(' '))
}

// —— 00-index.md 里写死的计数与实际一致 ——
{
  const indexDoc = rd('00-index.md')
  const count = (file, level, idPattern) => {
    const dims = dimensions(file, level, idPattern)
    const ids = Object.keys(dims)
    return {
      caps: ids.reduce((n, id) => n + capsOf(dims[id]).length, 0),
      maxProbe: Math.max(...ids.flatMap((id) => dims[id].filter((l) => /^\| PB\d /.test(l)).map((l) => Number(/^\| PB(\d+)/.exec(l)[1])))),
    }
  }
  const dev = count('02-evaluate-development-harness-fine.md', 4, '(?:KN|CP|EV|ST|MT)\\d+')
  const rt = count('12-evaluate-runtime-harness-fine.md', 3, 'RT\\d+')
  const claims = [
    [`02 行写 PB1–PB${dev.maxProbe}`, new RegExp(`02-evaluate[^\\n]*\`PB1\`–\`PB${dev.maxProbe}\``)],
    [`02 行写 ${dev.caps} 条封顶`, new RegExp(`02-evaluate[^\\n]*${dev.caps} 条封顶`)],
    [`12 行写 PB1–PB${rt.maxProbe}`, new RegExp(`12-evaluate[^\\n]*\`PB1\`–\`PB${rt.maxProbe}\``)],
    [`12 行写 ${rt.caps} 条封顶`, new RegExp(`12-evaluate[^\\n]*${rt.caps} 条封顶`)],
    [`校验节写开发 ${dev.caps} 条 / 运行时 ${rt.caps} 条`, new RegExp(`开发 ${dev.caps} 条 / 运行时 ${rt.caps} 条`)],
  ]
  const wrong = claims.filter(([, re]) => !re.test(indexDoc)).map(([name]) => name)
  check('00-index.md 的探针范围与封顶条数与实际一致', wrong.length === 0, wrong.length ? `应为：${wrong.join('；')}` : '')
}

// —— 小节编号与引用自洽（拆分/搬运最容易在这里劈叉）——
{
  const docNum = {
    '01': '01-evaluate-development-harness-coarse.md',
    '02': '02-evaluate-development-harness-fine.md',
    '11': '11-evaluate-runtime-harness-coarse.md',
    '12': '12-evaluate-runtime-harness-fine.md',
    '21': '21-from-gaps-to-plan-coarse.md',
    '22': '22-from-gaps-to-plan-fine.md',
  }
  const secsOf = (f) => (rd(f).match(/^## (\d+) · /gm) ?? []).map((s) => Number(/## (\d+)/.exec(s)[1]))
  const appsOf = (f) => (rd(f).match(/^## 附录 ([A-C])/gm) ?? []).map((s) => /附录 ([A-C])/.exec(s)[1])
  const secs = {}, apps = {}
  for (const [n, f] of Object.entries(docNum)) { secs[n] = secsOf(f); apps[n] = appsOf(f) }

  const notSeq = Object.entries(secs).filter(([, list]) => {
    const want = list.map((_, i) => (list[0] === 0 ? i : i + 1))
    return list.join(',') !== want.join(',')
  })
  check('小节编号连续且无重复', notSeq.length === 0, notSeq.map(([n, l]) => `${n}: ${l.join(',')}`).join(' | '))

  const tocBad = []
  for (const [n, f] of Object.entries(docNum)) {
    const body = rd(f), from = body.indexOf('## 目录')
    const toc = from < 0 ? '' : body.slice(from, body.indexOf('\n---', from))
    const inToc = [...toc.matchAll(/^\s*- \[(\d+) · /gm)].map((m) => Number(m[1]))
    if (inToc.join(',') !== secs[n].join(',')) tocBad.push(`${n}: 目录 ${inToc.join(',')} vs 正文 ${secs[n].join(',')}`)
  }
  check('目录覆盖且仅覆盖本文小节', tocBad.length === 0, tocBad.slice(0, 2).join(' | '))

  const secRefBad = []
  for (const [n, f] of Object.entries(docNum)) {
    for (const m of rd(f).matchAll(/第 (\d+) 节/g)) if (!secs[n].includes(Number(m[1]))) secRefBad.push(`${n} 第 ${m[1]} 节`)
  }
  check('文内「第 N 节」都存在', secRefBad.length === 0, secRefBad.slice(0, 3).join(' | '))

  const crossBad = []
  const crossDocs = { ...docNum, IDX: '00-index.md' }
  for (const [n, f] of Object.entries(crossDocs)) {
    for (const m of rd(f).matchAll(/\b(0[12]|1[12]|2[12]) (§|第 )(\d+)/g)) {
      const target = m[1], num = Number(m[3])
      if (!secs[target].includes(num)) crossBad.push(`${n} → ${target} §${num}`)
    }
  }
  check('跨文档小节引用都指向存在的小节', crossBad.length === 0, crossBad.slice(0, 3).join(' | '))

  const appBad = []
  for (const [n, f] of Object.entries(docNum)) {
    for (const m of rd(f).matchAll(/(?:(\d\d) )?(?:的)?附录 ([A-C])/g)) {
      const target = m[1] ?? n
      if (!apps[target].includes(m[2])) appBad.push(`${n} → ${target} 附录 ${m[2]}`)
    }
  }
  check('附录引用都指向存在的附录', appBad.length === 0, appBad.slice(0, 3).join(' | '))
}

// —— 粗粒度文档：稳定层必须具备的导航与档位说明 ——
for (const [coarse, fine, dimCount] of [
  ['01-evaluate-development-harness-coarse.md', '02-evaluate-development-harness-fine.md', 17],
  ['11-evaluate-runtime-harness-coarse.md', '12-evaluate-runtime-harness-fine.md', 11],
]) {
  const c = rd(coarse), tag = coarse.slice(0, 2)
  check(`${tag} 含两轴与成熟度档`, gloss('\\*\\*覆盖面~\\*\\*').test(c) && gloss('\\*\\*约束力~\\*\\*').test(c) && /MG0/.test(c))
  const rows = (c.match(/^\| `(?:KN|CP|EV|ST|MT|RT)\d+` /gm) ?? []).length
  check(`${tag} 粗判一览 ${dimCount} 行`, rows === dimCount, `实为 ${rows}`)
  const fineIds = new Set([...rd(fine).matchAll(/^#{3,4} ((?:KN|CP|EV|ST|MT|RT)\d+) /gm)].map((m) => m[1]))
  const coarseIds = new Set([...c.matchAll(/^\| `((?:KN|CP|EV|ST|MT|RT)\d+)` /gm)].map((m) => m[1]))
  check(`${tag} 粗判一览 = 细粒度维度集合`, fineIds.size === coarseIds.size && [...fineIds].every((x) => coarseIds.has(x)),
    `粗 ${coarseIds.size} / 细 ${fineIds.size}`)
  check(`${tag} 指向细粒度`, c.includes(`./${fine}`))
  check(`${tag} 不含探针、封顶段与封顶箭头`, !/^\| PB\d /m.test(c) && !gloss('^\\*\\*封顶规则~\\*\\*', 'm').test(c) && !/→\s*\**(?:覆盖面|约束力)/.test(c))

  // 粗细两份只允许名字 + 一行概述的重复；长句整行出现在两边说明复制了段落
  const fineLines = new Set(rd(fine).split('\n').map((l) => l.trim()))
  const shared = [...new Set(c.split('\n').map((l) => l.trim()))].filter((l) => l.length >= 30 && fineLines.has(l))
  check(`${tag} 与细粒度之间无整行复制（≥30 字）`, shared.length === 0, shared.slice(0, 2).map((l) => l.slice(0, 40)).join(' | '))
}

// —— 语义口径：评分与施工不能各说各话 ——
{
  const d01 = rd('01-evaluate-development-harness-coarse.md')
  const d02 = rd('02-evaluate-development-harness-fine.md')
  const d11 = rd('11-evaluate-runtime-harness-coarse.md')
  const d21 = rd('21-from-gaps-to-plan-coarse.md')
  const d22 = rd('22-from-gaps-to-plan-fine.md')
  const indexDoc = rd('00-index.md')

  const probeCount = (file, level, idPattern) => {
    const dims = dimensions(file, level, idPattern)
    return Object.values(dims).reduce((n, lines) => n + lines.filter((l) => /^\| PB\d /.test(l)).length, 0)
  }
  const devProbes = probeCount('02-evaluate-development-harness-fine.md', 4, '(?:KN|CP|EV|ST|MT)\\d+')
  const rtProbes = probeCount('12-evaluate-runtime-harness-fine.md', 3, 'RT\\d+')
  const probeClaims = []
  for (const [f, body] of files.map((f) => [f, rd(f)])) {
    for (const m of body.matchAll(/(\d+) 个探针/g)) {
      const n = Number(m[1])
      if (n !== devProbes && n !== rtProbes) probeClaims.push(`${f}: ${n}（开发 ${devProbes} / 运行时 ${rtProbes}）`)
    }
  }
  check('「N 个探针」与实际探针行数一致', probeClaims.length === 0, probeClaims.join(' | '))

  check('CP1 填 IG6', /CP1 意图入口（Work intake） \| IG6/.test(d01) && /\*\*填的缺口\*\*：IG6/.test(dimensions('02-evaluate-development-harness-fine.md', 4, 'CP1')['CP1'].join('\n')))
  check('21 症状表里 CP1 挂 IG6', /\| IG6 \| CP1 意图入口/.test(d21))

  const cap0 = [
    ['01', d01, '覆盖面 0'],
    ['11', d11, '覆盖面 0'],
    ['11', d11, '约束力 0'],
  ]
  check('粗判信号写出封顶 0（ST3 / RT5 / RT6 / RT10）', cap0.every(([, t, s]) => t.includes(s)) && (d11.match(/覆盖面 0/g) ?? []).length >= 2)

  check('EV2「最近一次为红」只在历史可见时扣分', /历史不可见/.test(d01) && /历史可见/.test(d02) && /历史不可见时这一问记证据受限/.test(d02))
  check('LX2 只有一个实现时记 N/A，不判不及格', /只有一个实现时本实验是 N\/A，不判不及格/.test(d11))
  check('收工线把未触发的维排除在外', /未触发/.test(d21) && /不挡收工/.test(d21) && /不计入 01 成熟度档的"多数"分母/.test(d21) && /不计入分母/.test(d01) && /不计入分母/.test(d11))
  check('同一事实只记一条缺口', /同一侧的同一事实只记一条缺口/.test(d21))
  check('快诊六维不是施工前置', /不要按快诊六维直接开工/.test(d21))
  check('没有压力时记未触发而不是 N/A', /记「未触发」，不标 N\/A/.test(d01) && /记「未触发」，不标 N\/A/.test(d11))
  check('评分卡证据状态含未触发', /未触发 \/ 未评/.test(d01) && /未触发 \/ N\/A/.test(d11))
  check('最痛的三维不含未触发', /只在已经在评、且没有标「未触发」的维里数/.test(d01) && /只在没标「未触发」的维里数/.test(d21))
  check('EV2 第二问只压覆盖面', /它不看 CI 历史，也不改约束力/.test(d01))
  check('最便宜的三刀不把整维算成已触发', /不把 RT1、RT4 整维算成已触发/.test(d21))
  check('11 没有快诊模式', !/快诊/.test(d11))

  check('00-index.md 维护表指向 21 与 22', /\| `21` \|/.test(indexDoc) && /\| `22` \|/.test(indexDoc) && !/\| `20` \|/.test(indexDoc))
  check('00-index.md 计数是六份文档、八个文件', /这六份文档/.test(indexDoc) && /八个文件/.test(indexDoc) && !/这五份文档/.test(indexDoc))
  check('22 运行时处置卡是三级标题', !/^#### RT/m.test(d22) && (d22.match(/^### RT\d+ /gm) ?? []).length === 11)
  check('RT5 处置卡用全名', /^### RT5 能力 seam 与可替换性 /m.test(d22))
}

console.log(fails ? `\n${fails} 项未通过` : '\n全部通过')
process.exit(fails ? 1 : 0)
