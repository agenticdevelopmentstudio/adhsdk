import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

// Where the admin client's gates get adh's admin OpenAPI document, modelled on adh-api-types'
// src/__tests__/adh-spec.ts.
//
// The document belongs to adh (adhbackend's `src/adh/openapi.admin.json`). adhsdk tracks one
// copy of it beside this package, `openapi.admin.json`, and `generate` builds src/schema.ts from
// that copy. The route gate reads the same copy, so it always runs.
//
// Two variables point the drift gates at adh's own files; each gate skips loudly when its
// variable is unset:
//   ADH_OPENAPI_ADMIN_SPEC  adhbackend's openapi.admin.json, compared byte for byte with the copy
//   ADH_ADMIN_MANIFEST      adhbackend's admin route manifest, whose operations must be the copy's
// Set-but-wrong is never tolerated: it throws, because a typo'd path must not read as "skip".

export const TRACKED_ADMIN_SPEC = fileURLToPath(new URL('../../openapi.admin.json', import.meta.url))

function fromEnv(name: string): string | null {
  const raw = process.env[name]?.trim()
  if (!raw) return null
  const path = resolve(raw)
  if (!existsSync(path)) {
    throw new Error(`${name} points at ${path}, which does not exist. A wrong path must fail loudly.`)
  }
  return path
}

/** adhbackend's admin document, when ADH_OPENAPI_ADMIN_SPEC names it. */
export const ADH_OPENAPI_ADMIN_SPEC: string | null = fromEnv('ADH_OPENAPI_ADMIN_SPEC')

/** adhbackend's admin route manifest, when ADH_ADMIN_MANIFEST names it. */
export const ADH_ADMIN_MANIFEST: string | null = fromEnv('ADH_ADMIN_MANIFEST')

export function skipNotice(gate: string, variable: string): void {
  console.warn(
    `SKIPPED ${gate}: ${variable} is unset, so the tracked ${TRACKED_ADMIN_SPEC} ` +
      `was compared with nothing. Set it to adhbackend's file to run this gate.`,
  )
}

export function readJson<T>(path: string, what: string): T {
  try {
    return JSON.parse(readFileSync(path, 'utf8')) as T
  } catch (cause) {
    throw new Error(`${what} at ${path} could not be read as JSON.`, { cause })
  }
}

export type AdminOperation = { operationId?: string; description?: string }
export type AdminSpec = { paths: Record<string, Record<string, AdminOperation>> }

/** The tracked admin document. */
export function loadAdminSpec(): AdminSpec {
  return readJson<AdminSpec>(TRACKED_ADMIN_SPEC, 'the tracked admin document')
}
