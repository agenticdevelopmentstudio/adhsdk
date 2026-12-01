import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

// Where the two drift gates get adh's OpenAPI spec — the one input neither of
// them can derive.
//
// The spec belongs to adh (adhbackend's `src/adh/openapi.v1.json`, served live at
// https://api.agenticdeveloperhub.com/v1/openapi.json). adhsdk tracks one copy of it
// beside this package, `openapi.v1.json`, and the generators build the untracked
// generated modules from that copy. The gates read the same copy by default, so they
// always run: they check the generators' projection, never just a skip.
//
// `ADH_OPENAPI_SPEC` points them at another spec instead — adh's own gate sets it to a
// fresh dump. Set-but-wrong is never tolerated: it throws, because a typo'd path must
// not read as "use the default".

const TRACKED_V1_SPEC = fileURLToPath(new URL('../../openapi.v1.json', import.meta.url))

const raw = process.env.ADH_OPENAPI_SPEC?.trim()

export const ADH_SPEC_PATH: string | null = raw
  ? resolve(raw)
  : existsSync(TRACKED_V1_SPEC)
    ? TRACKED_V1_SPEC
    : null

// The legacy `openapi.json` the /v1 routes replay onto. Only the CRUD gate reads it,
// and only as a fallback for a table whose /v1 collection path lacks `x-exposure`:
// `ADH_OPENAPI_LEGACY_SPEC`, else an `openapi.json` beside the /v1 spec
// (tools/gen_table_metadata.py resolves it the same way).
const rawLegacy = process.env.ADH_OPENAPI_LEGACY_SPEC?.trim()

function besideV1(): string | null {
  if (!ADH_SPEC_PATH) return null
  const beside = join(dirname(ADH_SPEC_PATH), 'openapi.json')
  return beside !== ADH_SPEC_PATH && existsSync(beside) ? beside : null
}

export const ADH_LEGACY_SPEC_PATH: string | null = rawLegacy ? resolve(rawLegacy) : besideV1()

export function skipNotice(gate: string): void {
  console.warn(
    `SKIPPED ${gate}: ADH_OPENAPI_SPEC is unset and the tracked ${TRACKED_V1_SPEC} ` +
      `is missing, so the generated module was cross-checked against nothing.`,
  )
}

function readJson<T>(path: string, envVar: string): T {
  try {
    return JSON.parse(readFileSync(path, 'utf8')) as T
  } catch (cause) {
    throw new Error(
      `${envVar} points at ${path}, which could not be read as ` +
        `JSON. A wrong path must fail loudly — it must not read as "no adh checkout".`,
      { cause },
    )
  }
}

export function loadAdhSpec<T>(): T {
  if (!ADH_SPEC_PATH) {
    throw new Error('loadAdhSpec() called with no /v1 spec available')
  }
  return readJson<T>(ADH_SPEC_PATH, 'ADH_OPENAPI_SPEC')
}

export function loadAdhLegacySpec<T>(): T {
  if (!ADH_LEGACY_SPEC_PATH) {
    throw new Error('loadAdhLegacySpec() called with no legacy spec available')
  }
  return readJson<T>(ADH_LEGACY_SPEC_PATH, 'ADH_OPENAPI_LEGACY_SPEC')
}
