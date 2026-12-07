// @vitest-environment node
// These gates read files from disk through import.meta.url, which is a file: URL only
// under node; the package's jsdom default would make fileURLToPath throw.
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { describe, expect, it } from 'vitest'
import { loadAdminSpec, type AdminSpec } from './admin-spec'

// Every call the client makes must be a route of a document adhsdk tracks: the admin document
// beside this package, or adh-api-types' public /v1 document. A route the backend drops, or a
// typo, then fails here instead of answering 404 in the console.
//
// The gate reads each source file's string and template literals (comments skipped). A literal
// that starts with `/api/` is a call: `${…}` counts as one path segment, a `?query` tail is
// stripped, and a `${…}` glued to the end of the last segment (a query built elsewhere) is
// dropped. A template literal that starts with `${…}/` is a path built on a prefix constant,
// which the gate cannot read, so it fails: each call writes its full path.

const SRC = fileURLToPath(new URL('..', import.meta.url))
const V1_SPEC = fileURLToPath(new URL('../../../adh-api-types/openapi.v1.json', import.meta.url))
const HOLE = '\u0000'

/** Every string and template literal in `source`, with each `${…}` replaced by HOLE. */
export function literalsOf(source: string): string[] {
  const out: string[] = []
  let i = 0

  // Reads a template literal starting after its opening backtick; returns the index past its end.
  const template = (start: number): number => {
    let j = start
    let text = ''
    while (j < source.length && source[j] !== '`') {
      if (source[j] === '\\') {
        text += source.slice(j, j + 2)
        j += 2
      } else if (source[j] === '$' && source[j + 1] === '{') {
        text += HOLE
        j = code(j + 2, true)
      } else {
        text += source[j++]
      }
    }
    out.push(text)
    return j + 1
  }

  // Scans code from `start`; when `inHole`, stops past the `}` that closes the `${`.
  const code = (start: number, inHole: boolean): number => {
    let j = start
    let depth = 0
    while (j < source.length) {
      const c = source[j]
      if (c === '/' && source[j + 1] === '/') {
        while (j < source.length && source[j] !== '\n') j++
      } else if (c === '/' && source[j + 1] === '*') {
        const end = source.indexOf('*/', j + 2)
        j = end < 0 ? source.length : end + 2
      } else if (c === '"' || c === "'") {
        let k = j + 1
        let text = ''
        while (k < source.length && source[k] !== c && source[k] !== '\n') {
          if (source[k] === '\\') {
            text += source.slice(k, k + 2)
            k += 2
          } else text += source[k++]
        }
        out.push(text)
        j = k + 1
      } else if (c === '`') {
        j = template(j + 1)
      } else if (c === '{') {
        depth++
        j++
      } else if (c === '}') {
        if (inHole && depth === 0) return j + 1
        depth--
        j++
      } else j++
    }
    return j
  }

  while (i < source.length) i = code(i, false)
  return out
}

/** `{slug}`, `{id}` and a HOLE are the same segment: compare paths with their parameters blanked. */
const shape = (path: string): string => path.replace(/\{[^}]*\}/g, '{}').replace(/\/+$/, '')

/** The literal's path, `/api` stripped, in `shape`; or null when the literal is not a call. */
export function callPath(literal: string): string | null {
  if (!literal.startsWith('/api/')) return null
  let path = literal.split('?')[0] ?? ''
  path = path.replace(new RegExp(`([^/])${HOLE}+$`), '$1')
  path = path.replaceAll(HOLE, '{}')
  return shape(path.slice('/api'.length))
}

/** Each literal of `source` that the documents' paths do not hold, as a message. */
export function offenders(file: string, source: string, known: Set<string>): string[] {
  const found: string[] = []
  for (const literal of literalsOf(source)) {
    if (literal.startsWith(HOLE + '/')) {
      found.push(`${file}: \`${literal.replaceAll(HOLE, '${…}')}\` is built on a prefix constant`)
      continue
    }
    const path = callPath(literal)
    if (path !== null && !known.has(path)) {
      found.push(`${file}: ${literal.replaceAll(HOLE, '${…}')} is in no tracked document`)
    }
  }
  return found
}

function knownPaths(...specs: AdminSpec[]): Set<string> {
  return new Set(specs.flatMap((s) => Object.keys(s.paths).map(shape)))
}

describe('the client calls only routes of a tracked document', () => {
  it('every call the client makes is in a tracked document', () => {
    const v1 = JSON.parse(readFileSync(V1_SPEC, 'utf8')) as AdminSpec
    const known = knownPaths(loadAdminSpec(), v1)
    const files = readdirSync(SRC).filter((f) => f.endsWith('.ts') && f !== 'schema.ts')
    expect(files.length).toBeGreaterThan(0)
    const found = files.flatMap((f) => offenders(f, readFileSync(join(SRC, f), 'utf8'), known))
    expect(found).toEqual([])
  })

  const known = knownPaths({
    paths: { '/usage/rates/{id}': {}, '/customer/transfer/preview': {}, '/v1/accounts': {} },
  })

  it('a planted unknown path is reported', () => {
    const source = 'authedJson(`/api/usage/rates/${encodeURIComponent(id)}`)\nauthedJson("/api/usage/ratez")'
    expect(offenders('x.ts', source, known)).toEqual(['x.ts: /api/usage/ratez is in no tracked document'])
  })

  it('a path with a query string matches its operation', () => {
    const source = [
      'authedJson(`/api/customer/transfer/preview?${params}`)',
      'authedJson("/api/v1/accounts?limit=1")',
      'authedJson(`/api/usage/rates/${id}${qs ? `?${qs}` : ""}`)',
      '// a comment naming /api/nowhere is not a call',
    ].join('\n')
    expect(offenders('x.ts', source, known)).toEqual([])
  })

  it('a path built on a prefix constant is reported', () => {
    const source = 'const BASE = "/api/usage"\nauthedJson(`${BASE}/rates`)'
    expect(offenders('x.ts', source, known)).toEqual([
      'x.ts: /api/usage is in no tracked document',
      'x.ts: `${…}/rates` is built on a prefix constant',
    ])
  })
})
