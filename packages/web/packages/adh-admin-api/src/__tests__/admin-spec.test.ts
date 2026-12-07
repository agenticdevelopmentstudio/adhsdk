// @vitest-environment node
// These gates read files from disk through import.meta.url, which is a file: URL only
// under node; the package's jsdom default would make fileURLToPath throw.
import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import {
  ADH_ADMIN_MANIFEST,
  ADH_OPENAPI_ADMIN_SPEC,
  TRACKED_ADMIN_SPEC,
  loadAdminSpec,
  readJson,
  skipNotice,
} from './admin-spec'

// The tracked admin document must be adh's, unchanged. adhbackend's `pnpm openapi:dump` writes
// both files these checks read: src/adh/openapi.admin.json and src/admin/manifest.json, the list
// of every admin route as "METHOD /path". Each check runs only when its variable names adh's file.

const METHODS = new Set(['get', 'post', 'put', 'patch', 'delete'])

describe('the tracked admin document is the backend\'s', () => {
  it('the tracked copy equals the backend\'s', () => {
    if (!ADH_OPENAPI_ADMIN_SPEC) {
      skipNotice('admin-spec bytes', 'ADH_OPENAPI_ADMIN_SPEC')
      return
    }
    const tracked = readFileSync(TRACKED_ADMIN_SPEC)
    const backend = readFileSync(ADH_OPENAPI_ADMIN_SPEC)
    expect(tracked.equals(backend), `${TRACKED_ADMIN_SPEC} differs from ${ADH_OPENAPI_ADMIN_SPEC}`).toBe(true)
  })

  it('the tracked copy\'s operations are the manifest\'s', () => {
    if (!ADH_ADMIN_MANIFEST) {
      skipNotice('admin-spec manifest', 'ADH_ADMIN_MANIFEST')
      return
    }
    const manifest = readJson<string[]>(ADH_ADMIN_MANIFEST, 'ADH_ADMIN_MANIFEST')
    const operations: string[] = []
    for (const [path, ops] of Object.entries(loadAdminSpec().paths)) {
      for (const method of Object.keys(ops)) {
        if (METHODS.has(method)) operations.push(`${method.toUpperCase()} ${path}`)
      }
    }
    expect(operations.length).toBeGreaterThan(0)
    expect([...operations].sort()).toEqual([...manifest].sort())
  })
})
