/**
 * Self-contained integrity checks for the source-digestion corpus.
 *
 * Validates strict UTF-8 and one trailing LF for corpus text, relative
 * Markdown links and fragments, every SVG figure's XML and entities, the
 * catalog/file-tree bijection and generated coverage matrix, Markdown table
 * shapes, charter-copy equality, canon evidence quotes against their cited
 * repo files, and the harness-idea claim register in harness-idea/claims.json.
 */

import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import {
  existsSync,
  readFileSync,
  readdirSync,
  statSync,
} from 'node:fs'
import {
  dirname,
  extname,
  isAbsolute,
  relative,
  resolve,
} from 'node:path'
import { fileURLToPath } from 'node:url'
import { applyCoverage, renderCoverage } from './render-indexes.mjs'

const corpusRoot = dirname(fileURLToPath(import.meta.url))
const repositoryRoot = dirname(corpusRoot)
const decoder = new TextDecoder('utf-8', { fatal: true })
// Corpus links track the upstream default branch, never a release tag or commit hash: a citation that
// carries a version stops pointing at maintained content once that version ages out, and re-pinning it
// edits every citing file on each synchronization. Edition facts belong in the sentence that states the
// verification baseline, not in the URL. Event and discussion permalinks are not content addressing.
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
const failures = []
const catalogPath = resolve(corpusRoot, 'catalog.json')
const coveragePath = resolve(corpusRoot, '_coverage', '00-index.md')
const catalog = loadCatalog()
const baselineCommit = catalog?.baseline?.commit ?? ''

/** Load the page/baseline catalog; a failure is recorded once and skips catalog checks. */
function loadCatalog() {
  try {
    const parsed = JSON.parse(readFileSync(catalogPath, 'utf8'))
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      failures.push('catalog.json: root must be an object')
      return null
    }
    return parsed
  } catch (error) {
    failures.push(`catalog.json: ${error instanceof Error ? error.message : String(error)}`)
    return null
  }
}

function corpusFiles(directory) {
  const files = []
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = resolve(directory, entry.name)
    if (entry.isDirectory()) files.push(...corpusFiles(path))
    else if (entry.isFile() && ['.md', '.mjs', '.svg'].includes(extname(entry.name))) files.push(path)
  }
  return files.sort()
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
  } catch (error) {
    report(path, undefined, `not valid UTF-8 (${error instanceof Error ? error.message : String(error)})`)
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
  const rel = relative(corpusRoot, path)
  if (rel.startsWith('_change_log/')) return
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
  for (const { line, text } of activeMarkdownLines(source)) {
    for (const url of markdownUrls(text)) {
      if (isExternal(url)) {
        if (url.includes('github.com/deepseek-ai/deepseek-harness/') && !dshExternalUrl.test(url)) {
          report(path, line, `DSH link must target the default branch, not a tag or commit: ${JSON.stringify(url)}`)
        } else {
          checkDshMasterUrl(path, line, url)
        }
        continue
      }
      const parts = linkParts(url)
      if (parts.path === undefined || (url.includes('#') && parts.fragment === undefined)) {
        report(path, line, `malformed percent escape in link ${JSON.stringify(url)}`)
        continue
      }
      const target = parts.path === '' ? path : resolve(dirname(path), parts.path)
      if (!pathInsideRepository(target)) {
        report(path, line, `relative link escapes the repository: ${JSON.stringify(url)}`)
        continue
      }
      if (!existsSync(target)) {
        report(path, line, `relative link target does not exist: ${JSON.stringify(url)}`)
        continue
      }
      if (parts.fragment === undefined || extname(target).toLowerCase() !== '.md') continue
      if (!statSync(target).isFile() || !markdownAnchors(target).has(parts.fragment)) {
        report(path, line, `Markdown fragment does not exist: ${JSON.stringify(url)}`)
      }
    }
  }
}

function xmlLocation(source, index) {
  return source.slice(0, index).split('\n').length
}

function checkEntities(path, source, value, offset) {
  for (let index = 0; index < value.length; index += 1) {
    if (value[index] !== '&') continue
    const entity = value.slice(index).match(/^&(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);/)
    if (entity === null) {
      report(path, xmlLocation(source, offset + index), 'invalid or unterminated XML entity')
      return
    }
    index += entity[0].length - 1
  }
}

function parseAttributes(path, source, body, bodyOffset, root) {
  let index = 0
  const attributes = new Map()
  while (index < body.length) {
    while (/\s/.test(body[index] ?? '')) index += 1
    if (index >= body.length) break
    const name = body.slice(index).match(/^[A-Za-z_:][A-Za-z0-9_.:-]*/)?.[0]
    if (name === undefined) {
      report(path, xmlLocation(source, bodyOffset + index), 'invalid XML attribute name')
      return undefined
    }
    index += name.length
    while (/\s/.test(body[index] ?? '')) index += 1
    if (body[index] !== '=') {
      report(path, xmlLocation(source, bodyOffset + index), `attribute ${JSON.stringify(name)} is missing =`)
      return undefined
    }
    index += 1
    while (/\s/.test(body[index] ?? '')) index += 1
    const quote = body[index]
    if (quote !== '"' && quote !== "'") {
      report(path, xmlLocation(source, bodyOffset + index), `attribute ${JSON.stringify(name)} must use quotes`)
      return undefined
    }
    const valueStart = index + 1
    const valueEnd = body.indexOf(quote, valueStart)
    if (valueEnd === -1) {
      report(path, xmlLocation(source, bodyOffset + index), `attribute ${JSON.stringify(name)} has no closing quote`)
      return undefined
    }
    const value = body.slice(valueStart, valueEnd)
    if (value.includes('<')) report(path, xmlLocation(source, bodyOffset + valueStart), 'attribute value contains an unescaped <')
    checkEntities(path, source, value, bodyOffset + valueStart)
    if (attributes.has(name)) report(path, xmlLocation(source, bodyOffset + index), `duplicate attribute ${JSON.stringify(name)}`)
    attributes.set(name, value)
    index = valueEnd + 1
  }
  if (root && attributes.get('xmlns') !== 'http://www.w3.org/2000/svg') {
    report(path, xmlLocation(source, bodyOffset), 'root <svg> must declare xmlns="http://www.w3.org/2000/svg"')
  }
  return attributes
}

function findTagEnd(source, start) {
  let quote
  for (let index = start; index < source.length; index += 1) {
    const character = source[index]
    if (quote !== undefined) {
      if (character === quote) quote = undefined
      continue
    }
    if (character === '"' || character === "'") quote = character
    else if (character === '>') return index
  }
  return -1
}

function checkSvg(path, source) {
  const stack = []
  let rootSeen = false
  let rootClosed = false
  let index = 0

  while (index < source.length) {
    const open = source.indexOf('<', index)
    const textEnd = open === -1 ? source.length : open
    const text = source.slice(index, textEnd)
    checkEntities(path, source, text, index)
    if (stack.length === 0 && text.trim() !== '') report(path, xmlLocation(source, index), 'text appears outside the root element')
    if (open === -1) break

    if (source.startsWith('<!--', open)) {
      const end = source.indexOf('-->', open + 4)
      if (end === -1) {
        report(path, xmlLocation(source, open), 'unterminated XML comment')
        return
      }
      if (source.slice(open + 4, end).includes('--')) report(path, xmlLocation(source, open), 'XML comment contains --')
      index = end + 3
      continue
    }
    if (source.startsWith('<![CDATA[', open)) {
      const end = source.indexOf(']]>', open + 9)
      if (end === -1) {
        report(path, xmlLocation(source, open), 'unterminated CDATA section')
        return
      }
      if (stack.length === 0) report(path, xmlLocation(source, open), 'CDATA appears outside the root element')
      index = end + 3
      continue
    }
    if (source.startsWith('<?', open)) {
      const end = source.indexOf('?>', open + 2)
      if (end === -1) {
        report(path, xmlLocation(source, open), 'unterminated XML processing instruction')
        return
      }
      if (rootSeen) report(path, xmlLocation(source, open), 'processing instruction appears after the root element begins')
      index = end + 2
      continue
    }
    if (source.startsWith('<!', open)) {
      report(path, xmlLocation(source, open), 'DOCTYPE and other XML declarations are not allowed in corpus SVGs')
      return
    }

    const end = findTagEnd(source, open + 1)
    if (end === -1) {
      report(path, xmlLocation(source, open), 'unterminated XML tag')
      return
    }
    let tag = source.slice(open + 1, end)
    if (tag.startsWith('/')) {
      const name = tag.match(/^\/\s*([A-Za-z_:][A-Za-z0-9_.:-]*)\s*$/)?.[1]
      if (name === undefined) {
        report(path, xmlLocation(source, open), 'invalid XML closing tag')
      } else if (stack.at(-1) !== name) {
        report(path, xmlLocation(source, open), `closing </${name}> does not match <${stack.at(-1) ?? 'none'}>`)
      } else {
        stack.pop()
        if (stack.length === 0) rootClosed = true
      }
      index = end + 1
      continue
    }

    const selfClosing = /\/\s*$/.test(tag)
    if (selfClosing) tag = tag.replace(/\/\s*$/, '')
    const name = tag.match(/^\s*([A-Za-z_:][A-Za-z0-9_.:-]*)/)?.[1]
    if (name === undefined) {
      report(path, xmlLocation(source, open), 'invalid XML opening tag')
      index = end + 1
      continue
    }
    const nameStart = tag.indexOf(name)
    const attributes = tag.slice(nameStart + name.length)
    if (rootClosed) report(path, xmlLocation(source, open), 'more than one root element')
    const isRoot = !rootSeen
    if (isRoot) {
      rootSeen = true
      if (name !== 'svg') report(path, xmlLocation(source, open), `root element must be <svg>, got <${name}>`)
    }
    parseAttributes(path, source, attributes, open + 1 + nameStart + name.length, isRoot)
    if (!selfClosing) stack.push(name)
    else if (isRoot) rootClosed = true
    index = end + 1
  }

  if (!rootSeen) report(path, undefined, 'has no root <svg> element')
  if (stack.length > 0) report(path, undefined, `unclosed XML tag <${stack.at(-1)}>`)
  checkSvgVisualStandard(path, source)
}

/**
 * Enforce the White-Canvas Design System across corpus SVGs:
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
      report(path, xmlLocation(source, m.index ?? 0), `SVG visual standard: font-size ${size} is below minimum 10`)
    }
  }
  if (/<(?:foreignObject|script)\b/i.test(source)) {
    report(path, undefined, 'SVG visual standard: <foreignObject> and <script> are forbidden')
  }
  if (/\b(?:xlink:)?href\s*=\s*["']https?:/i.test(source)) {
    report(path, undefined, 'SVG visual standard: external http(s) href references are forbidden')
  }
}

const claimsPath = resolve(corpusRoot, 'harness-idea', 'claims.json')

/**
 * Content-freshness gates added after the 0008 independent recheck:
 * (1) orphan pages — a numbered mechanism page that no other corpus page or
 *     topic map links to can silently rot (the deletion wave left three);
 * (2) retired-term scan — a retired product name asserted in present tense
 *     without a retirement annotation nearby is the dominant staleness shape.
 */
const orphanExemptPrefixes = ['_change_log', '_coverage', 'figures']
const orphanExemptNames = new Set(['00-index.md', '00-map.md', 'README.md'])

function checkOrphanPages() {
  const files = corpusFiles(corpusRoot).filter(path => extname(path) === '.md')
  const sources = new Map(files.map(path => [path, readFileSync(path, 'utf8')]))
  for (const path of files) {
    const rel = relative(corpusRoot, path)
    const segments = rel.split('/')
    // Two levels for a flat topic, three for a topic that groups sub-axes
    // (e.g. plugin-system/lifecycle); deeper paths stay unenforced.
    if (segments.length !== 2 && segments.length !== 3) continue
    const topic = segments.length === 3 ? `${segments[0]}/${segments[1]}` : segments[0]
    const filename = segments[segments.length - 1]
    if (orphanExemptPrefixes.includes(segments[0]) || orphanExemptNames.has(filename)) continue
    if (!/^\d{2}/.test(filename)) continue
    const basename = filename.replace(/\.md$/, '')
    let referenced = false
    for (const [other, source] of sources) {
      if (other === path) continue
      if (source.includes(basename)) { referenced = true; break }
    }
    if (!referenced) report(path, undefined, 'orphan page: no other corpus file references it (link it from the topic map or delete it)')
  }
}

/**
 * Terms whose product owners were retired by the 0008 span. A hit is only a
 * finding when the surrounding lines do not mark it as history (retirement
 * wording or strikethrough) — the corpus deliberately keeps annotated history.
 */
const retiredTerms = [
  'agent-presets',
  'code-runtime-python',
  'dsh-e2b',
  'fs-e2b',
  'subprocess-e2b',
  'ctx\\.e2b',
  'settings-file(?!\\.ts)',
  'installSection',
  'settings\\.plugin\\.item',
  'cordis_define',
  'cordis_run',
  'cordis_stop',
  'cordis_undefine',
  'cordis_inspect_self',
  'cordis_inspect_list',
  'cordis_inspect_query',
  'followup_task',
  'composeLive',
  'watchUserPatches',
  'healProfilesModuleFallback',
  'agent/session-start',
  'dsh-tool-executor-native',
  'dsh-tool-executor-ptc',
  'dsh-client-ui-rewind',
  'dsh-cua-bundle',
  'ui-settings-plugin-inventory',
  'dsh-experimental-ptc-runtime-python',
  'dsh-tool-office',
  'prepareContinuable',
  'foldRequestHeader',
  'SystemPromptProjection',
  'docs/graph-atlas\\.md',
  'docs/module-graph\\.md',
  'docs/event-producer-consumer\\.md',
]
const retirementMarkers = [
  /退役/,
  /已删/,
  /已随/,
  /改名/,
  /历史/,
  /旧基线/,
  /旧名/,
  /当时/,
  /保留为/,
  /已不存在/,
  /已随 0\.1\.7/,
  /~~/,
  /0008 复核/,
  /RETIRED_BUNDLES/,
  /移除/,
  /不再存在/,
]

function checkRetiredTerms(files) {
  for (const path of files) {
    const ext = extname(path)
    if (ext !== '.md' && ext !== '.svg') continue
    const rel = relative(corpusRoot, path)
    if (rel.startsWith('_change_log') || rel.startsWith('_coverage') || rel === 'CORPUS-CHARTER.md' || rel === 'REDESIGN.md') continue
    const lines = readFileSync(path, 'utf8').split('\n')
    // A page whose head carries a 0008 状态注记 declaring the rename is
    // annotated for the whole page (mechanism pages keep pre-rename anchors).
    const pageAnnotated = ext === '.md' && lines.slice(0, 3).some(line => line.includes('状态注记') && line.includes('改名'))
    for (let index = 0; index < lines.length; index += 1) {
      const line = lines[index]
      for (const term of retiredTerms) {
        if (!new RegExp(term).test(line)) continue
        if (pageAnnotated) continue
        const window = lines.slice(Math.max(0, index - 2), index + 3).join('\n')
        if (retirementMarkers.some(marker => marker.test(window))) continue
        report(path, index + 1, `retired term ${term.replace(/\\\\/g, '')} asserted without a nearby retirement annotation`)
      }
    }
  }
}

/**
 * In a DSH repository checkout, verify that bare backticked repo paths and
 * `@deepseek-ai/dsh-*` package names in active pages still resolve on disk.
 */
function checkRepoReferences(files) {
  if (!isDshRepo) return
  const realPackages = new Set(['@deepseek-ai/dsh-root'])
  function addRealPackageName(text) {
    const name = JSON.parse(text)?.name
    if (typeof name === 'string') realPackages.add(name)
  }
  function collectPackages(dir) {
    if (!existsSync(dir)) return
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (entry.name === 'node_modules' || entry.name === '.git') continue
      const full = resolve(dir, entry.name)
      if (entry.isDirectory()) collectPackages(full)
      else if (entry.name === 'package.json') {
        try {
          addRealPackageName(readFileSync(full, 'utf8'))
        } catch (error) {
          // error: fixture package.json files may be deliberately malformed; skipping loses nothing.
        }
      }
    }
  }
  for (const rootDir of ['packages', 'vendor', 'apps', 'native/system', 'website']) {
    collectPackages(resolve(repositoryRoot, rootDir))
  }
  const examplePkgPattern = /(?:example|demo|my-|hello|foo|acme|custom|your-|kanban|company|plugin-name|sample|benchmarks$)/
  const pkgPattern = /@deepseek-ai\/dsh-[a-z0-9-]+/g
  const backtickPathPattern = /`((?:packages|apps|docs|scripts|\.agents|\.github|vendor|snapshots|python|native)\/[A-Za-z0-9_./@-]+?)(?::\d+(?:-\d+)?)?(?:#[^`]+)?`/g
  const skipPathPattern = /[*<>{}]|\.\.\.|(?:^|\/)(?:NN|yyyy|YYYY|foo|bar|my-|example|sample|rfc|rfcs|incidents|audit-0)/

  for (const path of files) {
    const ext = extname(path)
    if (ext !== '.md' && ext !== '.svg') continue
    const rel = relative(corpusRoot, path)
    if (rel.startsWith('_change_log/') || rel === '_coverage/00-corpus-maintenance.md' || rel === 'CORPUS-CHARTER.md' || rel === 'REDESIGN.md') continue
    const source = readFileSync(path, 'utf8')
    const allLines = source.split('\n')
    const lineItems = ext === '.md'
      ? activeMarkdownLines(source)
      : allLines.map((text, idx) => ({ line: idx + 1, text }))
    for (const { line, text } of lineItems) {
      const window = allLines.slice(Math.max(0, line - 3), line + 2).join('\n')
      if (retirementMarkers.some(marker => marker.test(window))) continue
      for (const match of text.matchAll(pkgPattern)) {
        const pkgName = match[0]
        if (pkgName.endsWith('-') || examplePkgPattern.test(pkgName)) continue
        if (!realPackages.has(pkgName)) {
          report(path, line, `unknown workspace package ${JSON.stringify(pkgName)} (deleted or renamed in repo)`)
        }
      }
      if (ext !== '.md') continue
      for (const match of text.matchAll(backtickPathPattern)) {
        const targetRel = match[1].replace(/\/+$/, '')
        if (skipPathPattern.test(targetRel) || targetRel.startsWith('apps/desktop/.desktop-build/')) continue
        const abs = resolve(repositoryRoot, targetRel)
        if (!existsSync(abs)) {
          report(path, line, `backticked repo path does not exist: ${JSON.stringify(targetRel)}`)
        }
      }
    }
  }
}

/**
 * Canon evidence quotes must stay verbatim in their cited repo files. A quote
 * marked 原文/译 in a GLOSSARY cell, or stated under 它怎么说 on a prose page,
 * is split on ellipses and every fragment must be an exact substring of the
 * cited target's current content. Ellipses mark truncation; no other
 * normalization applies, so bold markers and link syntax inside a quote must
 * be carried verbatim or the quote must be re-cut to a contiguous plain span.
 * This is the narrow mitigation for the stale-citation gap: repo decoration
 * drift (bold, links, punctuation) breaks a quote even when the target file
 * and line still resolve.
 */
function checkCanonQuotes() {
  const canonDir = resolve(corpusRoot, 'canon')
  if (!existsSync(canonDir) || !statSync(canonDir).isDirectory()) return
  const pairPattern = /「([^」]*)」|（\[([^\]]*)\]\(([^)]+)\)[^）]*）/g
  const targetCache = new Map()

  function targetContent(canonPath, linkPath) {
    const target = resolve(dirname(canonPath), linkPath)
    if (!pathInsideRepository(target)) return { error: `quote source escapes the repository: ${JSON.stringify(linkPath)}` }
    if (!existsSync(target) || !statSync(target).isFile()) return { error: `quote source does not exist: ${JSON.stringify(linkPath)}` }
    if (!targetCache.has(target)) targetCache.set(target, readFileSync(target, 'utf8'))
    return { content: targetCache.get(target) }
  }

  function checkSegment(canonPath, line, segment) {
    const pending = []
    pairPattern.lastIndex = 0
    for (const match of segment.matchAll(pairPattern)) {
      if (match[1] !== undefined) {
        pending.push(match[1])
        continue
      }
      const linkPath = match[3]
      const { content, error } = targetContent(canonPath, linkPath)
      if (error !== undefined) {
        report(canonPath, line, error)
      } else {
        for (const quote of pending) {
          const fragments = quote.split(/…+/).map(fragment => fragment.trim()).filter(fragment => fragment.length >= 2)
          if (fragments.length === 0) report(canonPath, line, `evidence quote has no checkable fragment: ${JSON.stringify(quote)}`)
          for (const fragment of fragments) {
            if (!content.includes(fragment)) {
              report(canonPath, line, `evidence quote is not verbatim in ${JSON.stringify(linkPath)}: ${JSON.stringify(fragment)}`)
            }
          }
        }
      }
      pending.length = 0
    }
    for (const quote of pending) {
      report(canonPath, line, `evidence quote has no source link: ${JSON.stringify(quote)}`)
    }
  }

  for (const entry of readdirSync(canonDir).sort()) {
    if (!entry.endsWith('.md')) continue
    const path = resolve(canonDir, entry)
    const source = decodeText(path)
    if (source === undefined) continue
    const lines = source.split('\n')
    for (let index = 0; index < lines.length; index += 1) {
      const line = lines[index]
      if (/^\s*\|/.test(line) && line.includes('**原文**')) {
        for (const cell of line.split('|')) {
          if (cell.includes('**原文**')) checkSegment(path, index + 1, cell)
        }
      } else if (line.includes('**它怎么说**')) {
        checkSegment(path, index + 1, line.split('**它怎么说**')[1])
      } else if (line.includes('**原文**')) {
        const match = line.match(/\*\*原文\*\*([\s\S]*?)(?=\*\*|$)/)
        if (match !== null) checkSegment(path, index + 1, match[1])
      }
    }
  }
}


// 出处标记与 08-judgement-discipline.md 的出处分级表一致：本专题不使用外部
// 资料作为证据，事实一律以 DSH 官方文件与基线为准。
const claimStatuses = new Set([
  '原文',
  '源码',
  '推断',
  '框架',
])
const claimMetrics = new Set([
  'notes-md-total',
  'notes-implemented-md',
  'architecture-extension-rows',
  'package-total',
  'package-group-total',
  'client-package-total',
  'experimental-package-total',
  'remote-import-count',
  'forwarded-event-count',
  'vendor-local-modification-count',
  'testing-doc-lines',
  'ctx-service-count',
  'notes-archived-md',
  'tool-package-count',
])

function gitOutput(args) {
  try {
    return execFileSync('git', args, {
      cwd: repositoryRoot,
      encoding: 'utf8',
      maxBuffer: 16 * 1024 * 1024,
    })
  } catch (error) {
    report(claimsPath, undefined, `git ${args[0]} failed: ${error instanceof Error ? error.message : String(error)}`)
    return ''
  }
}

function gitTrackedLines(commit, prefix) {
  return gitOutput(['ls-tree', '-r', '--name-only', commit, prefix])
    .split('\n')
    .filter(line => line.length > 0)
}

/** Every owner package (packages/<group>/<pkg>/package.json) at a commit. */
function gitPackageOwners(commit) {
  return gitOutput(['ls-tree', '-r', '--name-only', commit, 'packages'])
    .split('\n')
    .filter(line => /^packages\/[^/]+\/[^/]+\/package\.json$/.test(line))
}

function computeClaimMetric(metric) {
  if (metric === 'notes-md-total') {
    return gitTrackedLines(baselineCommit, '.agents/notes')
      .filter(line => line.endsWith('.md')).length
  }
  if (metric === 'notes-implemented-md') {
    return gitTrackedLines(baselineCommit, '.agents/notes/implemented')
      .filter(line => line.endsWith('.md')).length
  }
  if (metric === 'notes-archived-md') {
    return gitTrackedLines(baselineCommit, '.agents/notes/archived')
      .filter(line => line.endsWith('.md')).length
  }
  if (metric === 'architecture-extension-rows') {
    const source = gitOutput(['show', `${baselineCommit}:docs/architecture.md`])
    const lines = source.split(/\r?\n/)
    const header = lines.findIndex(line => line.startsWith('| Goal | Mechanism |'))
    if (header === -1) return null
    let count = 0
    for (let index = header + 2; index < lines.length; index += 1) {
      const line = lines[index]
      if (!line.startsWith('|')) break
      if (/^\|[\s:|-]+\|$/.test(line)) continue
      count += 1
    }
    return count
  }
  if (metric === 'package-total') return gitPackageOwners(baselineCommit).length
  if (metric === 'package-group-total') {
    return gitOutput(['ls-tree', '-d', '--name-only', baselineCommit, 'packages/'])
      .split('\n')
      .filter(line => /^packages\/[^/]+$/.test(line)).length
  }
  if (metric === 'client-package-total') {
    return gitPackageOwners(baselineCommit).filter(line => line.startsWith('packages/client/')).length
  }
  if (metric === 'experimental-package-total') {
    return gitPackageOwners(baselineCommit).filter(line => line.startsWith('packages/experimental/')).length
  }
  if (metric === 'remote-import-count') {
    return gitOutput(['show', `${baselineCommit}:packages/api/remotes/src/client/index.ts`])
      .split(/\r?\n/)
      .filter(line => /^import .* from '.*\/remote'/.test(line)).length
  }
  if (metric === 'forwarded-event-count') {
    const source = gitOutput(['show', `${baselineCommit}:packages/api/remotes/src/remote-events.ts`])
    const start = source.indexOf('API_REMOTE_FORWARDED_EVENTS = [')
    if (start === -1) return null
    const body = source.slice(start)
    const end = body.indexOf('\n]')
    if (end === -1) return null
    return body.slice(0, end).split(/\r?\n/).filter(line => /^\s{2}\{ event: /.test(line)).length
  }
  if (metric === 'vendor-local-modification-count') {
    const source = gitOutput(['show', `${baselineCommit}:vendor/README.md`])
    const start = source.indexOf('\n## Local modifications')
    if (start === -1) return null
    const rest = source.slice(start + 1)
    const next = rest.indexOf('\n## ', 1)
    const section = next === -1 ? rest : rest.slice(0, next)
    return section.split(/\r?\n/).filter(line => /^(?:\d+\.\s|- \*\*[BUPV]\d+\b)/.test(line)).length
  }
  if (metric === 'testing-doc-lines') {
    const source = gitOutput(['show', `${baselineCommit}:docs/testing.md`])
    return source.endsWith('\n') ? source.split('\n').length - 1 : source.split('\n').length
  }
  if (metric === 'ctx-service-count') {
    return gitOutput(['show', `${baselineCommit}:docs/capability-seams.md`])
      .split(/\r?\n/).filter(line => /^\| `ctx\./.test(line)).length
  }
  if (metric === 'tool-package-count') {
    const source = gitOutput(['show', `${baselineCommit}:docs/tool-catalog.md`])
    const start = source.indexOf('## Tool Package Map')
    if (start === -1) return null
    const rest = source.slice(start + 1)
    const next = rest.indexOf('\n## ', 1)
    const section = next === -1 ? rest : rest.slice(0, next)
    return section.split(/\r?\n/).filter(line => /^\|/.test(line)).length - 2
  }
  return undefined
}

function checkClaimRegister() {
  if (!existsSync(claimsPath)) {
    report(claimsPath, undefined, 'harness-idea claim register is missing')
    return
  }
  const source = decodeText(claimsPath)
  if (source === undefined) return
  checkFileEnding(claimsPath, source)

  let register
  try {
    register = JSON.parse(source)
  } catch (error) {
    report(claimsPath, undefined, `not valid JSON (${error instanceof Error ? error.message : String(error)})`)
    return
  }
  if (register === null || typeof register !== 'object' || Array.isArray(register)) {
    report(claimsPath, undefined, 'claim register root must be a JSON object')
    return
  }

  try {
    execFileSync('git', ['cat-file', '-e', `${baselineCommit}^{commit}`], {
      cwd: repositoryRoot,
      stdio: 'ignore',
    })
  } catch {
    report(claimsPath, undefined, `baseline commit does not exist in this checkout: ${baselineCommit}`)
  }

  if (Object.hasOwn(register, 'baseline')) {
    report(claimsPath, undefined, 'baseline belongs to catalog.json; remove it from the claim register')
  }

  if (!Array.isArray(register.claims)) report(claimsPath, undefined, 'claims must be an array')
  if (!Array.isArray(register.metrics)) report(claimsPath, undefined, 'metrics must be an array')
  const entries = Array.isArray(register.claims) ? register.claims : []
  const metrics = Array.isArray(register.metrics) ? register.metrics : []
  const seen = new Set()

  for (const entry of entries) {
    const id = entry?.id
    if (typeof id !== 'string' || id.length === 0) {
      report(claimsPath, undefined, 'claim entry is missing a string id')
      continue
    }
    if (seen.has(id)) {
      report(claimsPath, undefined, `duplicate claim id ${JSON.stringify(id)}`)
      continue
    }
    seen.add(id)

    if (typeof entry.claim !== 'string' || entry.claim.trim().length === 0) {
      report(claimsPath, undefined, `${id}: claim must be a non-empty string`)
    }
    if (!claimStatuses.has(entry.status)) {
      report(claimsPath, undefined, `${id}: unknown status ${JSON.stringify(entry.status)}`)
    }
    if (typeof entry.falsified_by !== 'string' || entry.falsified_by.trim().length === 0) {
      report(claimsPath, undefined, `${id}: falsified_by must be a non-empty string`)
    }
    if (!Array.isArray(entry.sources) || entry.sources.length === 0) {
      report(claimsPath, undefined, `${id}: sources must be a non-empty array`)
      continue
    }
    for (const sourcePath of entry.sources) {
      if (typeof sourcePath !== 'string' || sourcePath.length === 0) {
        report(claimsPath, undefined, `${id}: source path must be a non-empty string`)
        continue
      }
      const target = resolve(repositoryRoot, sourcePath)
      if (!pathInsideRepository(target)) {
        report(claimsPath, undefined, `${id}: source escapes the repository: ${JSON.stringify(sourcePath)}`)
        continue
      }
      if (!existsSync(target) || !statSync(target).isFile()) {
        report(claimsPath, undefined, `${id}: source target does not exist: ${JSON.stringify(sourcePath)}`)
      }
    }
  }

  for (const metric of metrics) {
    const id = metric?.id
    if (typeof id !== 'string' || id.length === 0) {
      report(claimsPath, undefined, 'metric entry is missing a string id')
      continue
    }
    if (!claimMetrics.has(metric.metric)) {
      report(claimsPath, undefined, `${id}: unknown metric ${JSON.stringify(metric.metric)}`)
      continue
    }
    if (typeof metric.expected !== 'number') {
      report(claimsPath, undefined, `${id}: expected must be a number`)
      continue
    }
    const actual = computeClaimMetric(metric.metric)
    if (actual !== metric.expected) {
      report(claimsPath, undefined, `${id}: ${metric.metric} expected ${metric.expected}, computed ${String(actual)}`)
    }
  }

  return { claims: entries.length, metrics: metrics.length }
}

const catalogRoles = new Set(['map', 'mechanism', 'playbook', 'experiment', 'analysis', 'governance'])
const catalogStatuses = new Set(['reverified', 'carried', 'unrecorded', 'needs-recheck'])
const catalogSources = new Set(['page', 'topic', 'matrix'])

/** Confirm an object name resolves as a commit in this checkout. */
function commitExists(commit) {
  try {
    execFileSync('git', ['cat-file', '-e', `${commit}^{commit}`], { cwd: repositoryRoot, stdio: 'ignore' })
    return true
  } catch {
    return false
  }
}

/**
 * Validate catalog.json and its bijection with the Markdown page tree. The
 * catalog is the single home for the baseline, the page inventory, and each
 * page's verification point; a page missing from it is not covered by any
 * regeneration path, and a stale entry fails closed.
 */
function checkCatalog(files) {
  if (catalog === null) return null
  const catalogSource = decodeText(catalogPath)
  if (catalogSource !== undefined) checkFileEnding(catalogPath, catalogSource)
  if (catalog.schemaVersion !== 1) report(catalogPath, undefined, 'schemaVersion must be 1')
  const baseline = catalog.baseline
  if (baseline === null || typeof baseline !== 'object' || Array.isArray(baseline)) {
    report(catalogPath, undefined, 'baseline must be an object')
  } else {
    if (typeof baseline.tag !== 'string' || baseline.tag.length === 0) report(catalogPath, undefined, 'baseline.tag must be a non-empty string')
    if (typeof baseline.commit !== 'string' || !/^[0-9a-f]{40}$/.test(baseline.commit)) {
      report(catalogPath, undefined, 'baseline.commit must be a 40-character lowercase commit id')
    } else if (!commitExists(baseline.commit)) {
      report(catalogPath, undefined, `baseline.commit does not exist: ${baseline.commit}`)
    }
    if (typeof baseline.tag === 'string' && typeof baseline.commit === 'string') {
      try {
        const resolved = execFileSync('git', ['rev-parse', `${baseline.tag}^{commit}`], { cwd: repositoryRoot, encoding: 'utf8' }).trim()
        if (resolved !== baseline.commit) report(catalogPath, undefined, `baseline.tag ${baseline.tag} resolves to ${resolved}, not ${baseline.commit}`)
      } catch {
        report(catalogPath, undefined, `baseline.tag does not resolve: ${baseline.tag}`)
      }
    }
  }
  if (!Array.isArray(catalog.topics)) {
    report(catalogPath, undefined, 'topics must be an array')
    return null
  }

  const seenDirs = new Set()
  const seenPages = new Map()
  let pageCount = 0
  for (const topic of catalog.topics) {
    if (topic === null || typeof topic !== 'object' || Array.isArray(topic)) {
      report(catalogPath, undefined, 'topic entry must be an object')
      continue
    }
    if (typeof topic.dir !== 'string' || topic.dir.length === 0) {
      report(catalogPath, undefined, 'topic.dir must be a non-empty string')
      continue
    }
    if (seenDirs.has(topic.dir)) report(catalogPath, undefined, `duplicate topic.dir ${topic.dir}`)
    seenDirs.add(topic.dir)
    const dir = resolve(corpusRoot, topic.dir)
    if (!pathInsideRepository(dir) || !existsSync(dir) || !statSync(dir).isDirectory()) {
      report(catalogPath, undefined, `topic.dir does not exist: ${topic.dir}`)
      continue
    }
    if (typeof topic.title !== 'string' || topic.title.trim().length === 0) report(catalogPath, undefined, `${topic.dir}: title must be a non-empty string`)
    if (typeof topic.intent !== 'string' || topic.intent.trim().length === 0) report(catalogPath, undefined, `${topic.dir}: intent must be a non-empty string`)
    if (topic.kind !== 'topic' && topic.kind !== 'group') report(catalogPath, undefined, `${topic.dir}: kind must be topic or group`)
    if (typeof topic.map !== 'string' || topic.map.length === 0) {
      report(catalogPath, undefined, `${topic.dir}: map must be a non-empty string`)
    } else if (!existsSync(resolve(dir, topic.map))) {
      report(catalogPath, undefined, `${topic.dir}: map does not exist: ${topic.map}`)
    }
    if (!Array.isArray(topic.pages)) {
      report(catalogPath, undefined, `${topic.dir}: pages must be an array`)
      continue
    }
    for (const page of topic.pages) {
      if (page === null || typeof page !== 'object' || Array.isArray(page)) {
        report(catalogPath, undefined, `${topic.dir}: page entry must be an object`)
        continue
      }
      if (typeof page.file !== 'string' || page.file.length === 0) {
        report(catalogPath, undefined, `${topic.dir}: page.file must be a non-empty string`)
        continue
      }
      const target = resolve(dir, page.file)
      const prefix = `${dir}${process.platform === 'win32' ? '\\' : '/'}`
      if (!pathInsideRepository(target) || !target.startsWith(prefix)) {
        report(catalogPath, undefined, `${topic.dir}: page escapes the topic directory: ${page.file}`)
        continue
      }
      if (!existsSync(target) || !statSync(target).isFile()) report(catalogPath, undefined, `${topic.dir}: page does not exist: ${page.file}`)
      if (seenPages.has(target)) report(catalogPath, undefined, `page appears twice: ${page.file} (${seenPages.get(target)} and ${topic.dir})`)
      seenPages.set(target, topic.dir)
      pageCount += 1
      if (!catalogRoles.has(page.role)) report(catalogPath, undefined, `${topic.dir}/${page.file}: unknown role ${JSON.stringify(page.role)}`)
      if (!catalogStatuses.has(page.status)) report(catalogPath, undefined, `${topic.dir}/${page.file}: unknown status ${JSON.stringify(page.status)}`)
      if (page.source !== null && !catalogSources.has(page.source)) report(catalogPath, undefined, `${topic.dir}/${page.file}: unknown source ${JSON.stringify(page.source)}`)
      if (page.verifiedAt !== null) {
        if (typeof page.verifiedAt !== 'string' || !/^[0-9a-f]{40}$/.test(page.verifiedAt)) {
          report(catalogPath, undefined, `${topic.dir}/${page.file}: verifiedAt must be null or a 40-character commit id`)
        } else if (!commitExists(page.verifiedAt)) {
          report(catalogPath, undefined, `${topic.dir}/${page.file}: verifiedAt does not exist: ${page.verifiedAt}`)
        }
      }
      if (page.status === 'reverified' && baseline && typeof baseline.commit === 'string' && page.verifiedAt !== baseline.commit) {
        report(catalogPath, undefined, `${topic.dir}/${page.file}: status is reverified but verifiedAt (${String(page.verifiedAt)}) !== baseline.commit (${baseline.commit}); mark carried or reverify`)
      }
    }
  }

  const expected = new Map()
  for (const path of files) {
    if (extname(path) !== '.md') continue
    const rel = relative(corpusRoot, path)
    // Corpus-governance documents (index, charter, redesign plan, concept index) sit
    // outside the topic catalog; round records live under _change_log/ (upstream syncs)
    // and _coverage/ (corpus-self maintenance ledger).
    if (rel === '00-index.md' || rel === 'AGENTS.md' || rel === 'CONCEPT_INDEX.md' || rel === 'CORPUS-CHARTER.md' || rel === 'REDESIGN.md') continue
    if (rel.startsWith('_change_log/') || rel.startsWith('_coverage/')) continue
    expected.set(path, rel)
  }
  for (const [path, rel] of expected) {
    if (!seenPages.has(path)) report(path, undefined, `page is not registered in catalog.json: ${rel}`)
  }
  for (const target of seenPages.keys()) {
    if (!expected.has(target)) report(catalogPath, undefined, `catalog page is not an inventory page: ${relative(corpusRoot, target)}`)
  }
  return { topics: catalog.topics.length, pages: pageCount }
}

/** The committed coverage matrix must equal the catalog rendering. */
function checkCoverage() {
  if (catalog === null) return
  const source = decodeText(coveragePath)
  if (source === undefined) return
  try {
    const rendered = applyCoverage(catalog, source)
    if (rendered !== source) report(coveragePath, undefined, 'generated coverage matrix is stale; run node _digested/render-indexes.mjs')
  } catch (error) {
    report(coveragePath, undefined, error instanceof Error ? error.message : String(error))
  }
}

/** Every page must be linked from its topic map via a Markdown link. */
function checkMapLinks() {
  if (catalog === null) return
  for (const topic of catalog.topics) {
    if (!Array.isArray(topic.pages)) continue
    const mapPath = resolve(corpusRoot, topic.dir, topic.map)
    if (!existsSync(mapPath)) continue
    const source = readFileSync(mapPath, 'utf8')
    for (const page of topic.pages) {
      if (page.file === topic.map) continue
      const escaped = page.file.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
      const linkPattern = new RegExp(`\\]\\((?:\\.\\/)?${escaped}(?:#[^)]*)?\\)`)
      if (!linkPattern.test(source)) {
        report(mapPath, undefined, `topic map does not link ${page.file} with Markdown link syntax`)
      }
    }
  }
}

/** Every Markdown table row must have the same cell count as its header. */
function checkTables(files) {
  for (const path of files) {
    if (extname(path) !== '.md') continue
    const source = readFileSync(path, 'utf8')
    const lines = activeMarkdownLines(source)
    const count = (line) => line.replaceAll('\\|', '\u0000').split('|').length
    for (let index = 0; index + 1 < lines.length; index += 1) {
      const header = lines[index]
      if (!/^\s*\|/.test(header.text)) continue
      if (!/^\s*\|[\s:|-]+\|\s*$/.test(lines[index + 1].text)) continue
      const columns = count(header.text)
      if (count(lines[index + 1].text) !== columns) {
        report(path, lines[index + 1].line, `table delimiter has ${count(lines[index + 1].text) - 2} cells, header has ${columns - 2}`)
      }
      for (let row = index + 2; row < lines.length; row += 1) {
        if (!/^\s*\|/.test(lines[row].text)) break
        if (count(lines[row].text) !== columns) {
          report(path, lines[row].line, `table row has ${count(lines[row].text) - 2} cells, header has ${columns - 2}`)
        }
      }
    }
  }
}

/** The shared charter must be byte-identical in every sibling corpus present. */
function checkCharterCopies() {
  const charter = resolve(corpusRoot, 'CORPUS-CHARTER.md')
  if (!existsSync(charter)) return
  const expected = createHash('sha256').update(readFileSync(charter)).digest('hex')
  for (const sibling of ['_faq_on_digested', '_dsh_plugin_agent_ready_development', '_misc']) {
    const copy = resolve(repositoryRoot, sibling, 'CORPUS-CHARTER.md')
    if (!existsSync(copy)) continue
    const actual = createHash('sha256').update(readFileSync(copy)).digest('hex')
    if (actual !== expected) report(copy, undefined, 'charter copy differs from _digested/CORPUS-CHARTER.md')
  }
}

/**
 * Page-level baseline declarations are retired; the catalog owns the baseline.
 * Two shapes are rejected: the labelled declaration (产品源码基线：/专题基线：)
 * and a bare commit id presented as a baseline. Citation-time verification
 * points are legitimate but must read 当时核验 (see harness-idea), so a
 * baseline wording around a hex id is a second home for the one baseline fact.
 */
function checkBaselineDeclarations(files) {
  for (const path of files) {
    if (extname(path) !== '.md') continue
    const rel = relative(corpusRoot, path)
    if (rel === '00-index.md' || rel === 'CORPUS-CHARTER.md' || rel === 'REDESIGN.md') continue
    if (rel.startsWith('_change_log/') || rel.startsWith('_coverage/')) continue
    const lines = readFileSync(path, 'utf8').split('\n')
    for (let index = 0; index < lines.length; index += 1) {
      const line = lines[index]
      if (/(产品源码基线|专题基线)[：:]/.test(line)) {
        report(path, index + 1, 'page-level baseline declaration is retired; register the page in catalog.json instead')
      }
      if (/基线\s*`?[0-9a-f]{7,40}/.test(line) || /[0-9a-f]{7,40}`?\s+基线/.test(line) || /\bNEW\s*基线/.test(line)) {
        report(path, index + 1, 'a commit or NEW tag is presented as a baseline; keep the only baseline in catalog.json')
      }
      if (/当前\s*`?0\.[23]\.[0-9]+-(?:alpha|rc)\.[0-9]+/.test(line)) {
        report(path, index + 1, 'inline RC baseline label in mechanism page; keep versions in catalog.json')
      }
    }
  }
}

/**
 * Current-state corpus hygiene checks outside governance/ledger directories:
 * (1) 00-map.md pages must not pin repo file:line anchors;
 * (2) no strikethroughs (~~), NEW/OLD markers, or span/round narration;
 * (3) SVGs must not leak Markdown **bold** markers inside <text> nodes.
 */
function checkCorpusHygiene(files) {
  for (const path of files) {
    const rel = relative(corpusRoot, path)
    if (extname(path) === '.svg') {
      const lines = readFileSync(path, 'utf8').split('\n')
      for (let index = 0; index < lines.length; index += 1) {
        if (/<text[^>]*>.*\*\*.*\*\*/.test(lines[index])) {
          report(path, index + 1, 'SVG <text> contains literal Markdown **bold** markers')
        }
        if (/<text[^>]*>.*(?:(?:packages|apps|docs|scripts|vendor|\.agents|\.github)\/[^\s<"]+:\d+|\b[A-Za-z0-9_.-]+\.(?:ts|tsx|js|mjs|cjs|yml|yaml|json|md):\d+|[（(]:\d+)/.test(lines[index])) {
          report(path, index + 1, 'SVG <text> pins a brittle :line reference; use file + symbol only')
        }
      }
      continue
    }
    if (extname(path) !== '.md') continue
    if (rel === '00-index.md' || rel === 'CORPUS-CHARTER.md' || rel === 'REDESIGN.md') continue
    if (rel.startsWith('_change_log/') || rel.startsWith('_coverage/')) continue
    for (const { line, text } of activeMarkdownLines(readFileSync(path, 'utf8'))) {
      if (rel.endsWith('00-map.md') && /(?:packages|apps|scripts|docs|vendor|\.agents)\/[^\s)`#:]+:\d+/.test(text)) {
        report(path, line, 'topic 00-map.md must not pin repo :line numbers; use file + symbol only')
      }
      if (/~~/.test(text)) {
        report(path, line, 'strikethrough (~~) is retired outside _change_log/ and _coverage/')
      }
      if (/\b(NEW|OLD)\b/.test(text)) {
        report(path, line, 'historical span token NEW/OLD belongs in _change_log/, not mechanism pages')
      }
      if (/本跨度/.test(text) || /(?:^|\D)00(?:0[6-9]|1\d)\s*(?:起|复核|时代|独立反查|是复核)/.test(text)) {
        report(path, line, 'maintenance round narration belongs in _change_log/ or _coverage/, not mechanism pages')
      }
    }
  }
}

const files = corpusFiles(corpusRoot)
let markdownCount = 0
let scriptCount = 0
let svgCount = 0
let claimRegister = null

for (const path of files) {
  const source = decodeText(path)
  if (source === undefined) continue
  checkFileEnding(path, source)
  if (extname(path) === '.md') {
    markdownCount += 1
    checkMarkdownLinks(path, source)
  } else if (extname(path) === '.svg') {
    svgCount += 1
    checkSvg(path, source)
  } else {
    scriptCount += 1
  }
}

const catalogSummary = checkCatalog(files)
checkCoverage()
checkMapLinks()
checkTables(files)
checkCharterCopies()
checkBaselineDeclarations(files)
checkCorpusHygiene(files)
claimRegister = checkClaimRegister()
checkOrphanPages()
checkRetiredTerms(files)
checkRepoReferences(files)
checkCanonQuotes()

if (failures.length > 0) {
  console.error(`_digested verification failed with ${failures.length} problem(s):`)
  for (const failure of failures) console.error(`  ${failure}`)
  process.exitCode = 1
} else {
  const claims = claimRegister === null ? 'no claim register' : `${claimRegister.claims} claims and ${claimRegister.metrics} computed metrics`
  const inventory = catalogSummary === null ? '' : ` ${catalogSummary.topics} topics / ${catalogSummary.pages} catalog pages;`
  console.log(`_digested verification passed: ${markdownCount} Markdown files, ${scriptCount} scripts, ${svgCount} SVG files,${inventory} and ${claims}.`)
}
