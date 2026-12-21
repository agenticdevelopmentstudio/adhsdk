import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, it, expect } from 'vitest'
import { CRUD_TABLES, CRUD_SCHEMAS } from '@adh-sdk/crud'
import {
  ADH_LEGACY_SPEC_PATH,
  ADH_SPEC_PATH,
  loadAdhLegacySpec,
  loadAdhSpec,
  skipNotice,
} from './adh-spec'

// Drift gate: the generated module (crud's `generate`) must agree with adh's /v1 OpenAPI spec
// in BOTH directions. When the backend schema changes (spec regenerated), this fails
// until `pnpm gen:crud-metadata` is rerun — without re-implementing the generator's
// projection logic here.

// Single source of truth, shared with tools/gen_table_metadata.py: the schemas
// whose generic-CRUD tables the hub edits. The generator and this drift gate read
// the SAME list (allowed-schemas.json) so they can't drift apart.
const ALLOWED_SCHEMAS = new Set<string>(
  JSON.parse(readFileSync(resolve(process.cwd(), 'allowed-schemas.json'), 'utf8')) as string[],
)

type SpecOps = Record<string, unknown>

// Mirror of gen_table_metadata.py's HAND_WRITTEN_BASES: legacy bases whose /v1
// resource matches the generic-CRUD signature but which are hand-written routes the
// backend excludes from generic CRUD (src/crud/policy.ts).
const HAND_WRITTEN_BASES = new Set<string>([
  '/content/markdown',
  '/discussion/topics',
  '/discussion/posts',
  '/persona/provider-templates',
])

const LEGACY_BASE = /^\/([a-z-]+)\/([a-z-]+)$/

// The spec comes from ./adh-spec: the tracked openapi.v1.json, or ADH_OPENAPI_SPEC.
// Only if neither exists does the gate skip, loudly. The empty stub keeps
// collection-time helpers working in that state.
type Spec = { paths: Record<string, SpecOps> }
if (!ADH_SPEC_PATH) skipNotice('CRUD table metadata drift gate')
const spec: Spec = ADH_SPEC_PATH ? loadAdhSpec<Spec>() : { paths: {} }
const legacySpec: Spec | null = ADH_LEGACY_SPEC_PATH ? loadAdhLegacySpec<Spec>() : null

/** Optional-chaining walk into the untyped spec — a layout shift returns
 *  undefined for the caller to assert on with a named message, instead of a
 *  bare TypeError mid-dig. */
function dig(obj: unknown, ...keys: string[]): unknown {
  let node: unknown = obj
  for (const key of keys) {
    if (node == null || typeof node !== 'object') return undefined
    node = (node as Record<string, unknown>)[key]
  }
  return node
}

/** A request body's properties, with `allOf` members merged in — the /v1 gateway folds
 *  sub-resource writes into an update body as an `allOf` (POST /v1/applications/{id} is
 *  the row update plus client_auth and schema_grants), so the row's fields sit one level
 *  down. Same merge as gen_table_metadata.py's body_properties. */
function mergedProps(schema: unknown): Record<string, unknown> | undefined {
  if (schema == null || typeof schema !== 'object') return undefined
  const own = dig(schema, 'properties') as Record<string, unknown> | undefined
  const members = dig(schema, 'allOf')
  if (!Array.isArray(members)) return own
  const merged: Record<string, unknown> = { ...own }
  for (const member of members) Object.assign(merged, mergedProps(member))
  return merged
}

const bodyProps = (op: unknown): unknown =>
  mergedProps(dig(op, 'requestBody', 'content', 'application/json', 'schema'))

/** The legacy `METHOD path` pairs a /v1 operation replays (`x-adh-replaces`). */
function replaces(op: unknown): Array<[string, string]> {
  const list = dig(op, 'x-adh-replaces')
  if (!Array.isArray(list)) return []
  return list.map((entry) => {
    const [method, ...rest] = String(entry).split(' ')
    return [method!.toUpperCase(), rest.join(' ')]
  })
}

const escapeRe = (s: string): string => s.replace(/[/\-{}]/g, '\\$&')

/** The legacy generic-CRUD base a /v1 collection + item pair replays, or null. */
function legacyBaseFor(base: string, item: string): string | null {
  const coll = spec.paths[base]!
  const it = spec.paths[item]!
  for (const [method, legacy] of replaces(coll.get)) {
    if (method !== 'GET' || !LEGACY_BASE.test(legacy)) continue
    const itemRe = new RegExp(`^${escapeRe(legacy)}(/\\{[a-zA-Z0-9_]+\\})+$`)
    const has = (op: unknown, want: string, itemLevel: boolean): boolean =>
      replaces(op).some(([m, p]) => m === want && (itemLevel ? itemRe.test(p) : p === legacy))
    if (
      has(coll.post, 'POST', false) &&
      has(it.get, 'GET', true) &&
      has(it.post, 'PUT', true) &&
      has(it.delete, 'DELETE', true)
    ) {
      return legacy
    }
  }
  return null
}

/** /v1 collection paths that carry the full generic-CRUD signature, per schema allowlist. */
function specCrudBases(): Map<string, string> {
  const bases = new Map<string, string>()
  for (const [path, ops] of Object.entries(spec.paths)) {
    if (!path.startsWith('/v1/') || !('get' in ops) || !('post' in ops)) continue
    const itemRe = new RegExp(`^${escapeRe(path)}(/\\{[a-zA-Z0-9_]+\\})+$`)
    const items = Object.entries(spec.paths).filter(
      ([p, o]) => itemRe.test(p) && 'get' in o && 'post' in o && 'delete' in o,
    )
    if (items.length !== 1) continue
    const legacy = legacyBaseFor(path, items[0]![0])
    if (!legacy || HAND_WRITTEN_BASES.has(legacy)) continue
    if (!ALLOWED_SCHEMAS.has(LEGACY_BASE.exec(legacy)![1]!)) continue
    bases.set(path, legacy)
  }
  return bases
}

describe.skipIf(!ADH_SPEC_PATH)('generated table metadata ↔ openapi.v1.json drift gate', () => {
  it('covers every generic CRUD table in the allowlisted schemas', () => {
    const expected = new Set(specCrudBases().keys())
    const actual = new Set(Object.values(CRUD_TABLES).map((t) => t.basePath))
    expect(actual).toEqual(expected)
  })

  it('keys each table by the legacy /<schema>/<table> its /v1 resource replays', () => {
    const bases = specCrudBases()
    for (const table of Object.values(CRUD_TABLES)) {
      expect(bases.get(table.basePath), `${table.key} legacy base`).toBe(
        `/${table.schema}/${table.table}`,
      )
    }
  })

  it('every entry has its five operations in the spec', () => {
    for (const table of Object.values(CRUD_TABLES)) {
      const base = spec.paths[table.basePath]
      const item = spec.paths[table.itemPath]
      expect(base, `${table.key} base path missing from spec`).toBeDefined()
      expect(item, `${table.key} item path missing from spec`).toBeDefined()
      expect('get' in base! && 'post' in base!).toBe(true)
      expect('get' in item! && 'post' in item! && 'delete' in item!).toBe(true)
    }
  })

  it('is internally consistent (keys, paths, pk params, column names)', () => {
    for (const [key, table] of Object.entries(CRUD_TABLES)) {
      expect(table.key).toBe(key)
      expect(table.key).toBe(`${table.schema}/${table.table}`)
      expect(table.basePath.startsWith('/v1/')).toBe(true)
      expect(table.itemPath.startsWith(`${table.basePath}/`)).toBe(true)
      expect(table.pkParams.length).toBeGreaterThan(0)
      const names = new Set(table.columns.map((c) => c.name))
      expect(names.size).toBe(table.columns.length)
      // every single-pk table keys rows by a real column; composite path params
      // (scope/principal_id/…) must be row fields too
      for (const param of table.pkParams) {
        expect(names.has(param), `${key} pk param ${param} must be a column`).toBe(true)
      }
    }
  })

  it('column names match each table\'s spec row schema (catches renames)', () => {
    for (const table of Object.values(CRUD_TABLES)) {
      const props = dig(
        spec.paths[table.basePath],
        'get', 'responses', '200', 'content', 'application/json', 'schema',
        'properties', 'data', 'items', 'properties',
      )
      expect(props, `${table.key} row schema missing — spec layout shifted?`).toBeDefined()
      // `object` names the resource type, and a list-only field the backend marks
      // `x-list-annotation` is not a column; the generator leaves both out
      // (gen_table_metadata.py), and the comparison does the same.
      const columnProps = Object.entries(props as Record<string, { 'x-list-annotation'?: unknown }>)
        .filter(([name, prop]) => name !== 'object' && prop['x-list-annotation'] !== true)
        .map(([name]) => name)
      expect(
        table.columns.map((c) => c.name).sort(),
        `${table.key} columns drift from the spec — rerun pnpm gen:crud-metadata`,
      ).toEqual(columnProps.sort())
    }
  })

  it('createOnly matches create-minus-update body properties for every table', () => {
    for (const table of Object.values(CRUD_TABLES)) {
      const createProps = bodyProps(dig(spec.paths[table.basePath], 'post'))
      const updateProps = bodyProps(dig(spec.paths[table.itemPath], 'post'))
      expect(createProps, `${table.key} create body missing — spec layout shifted?`).toBeDefined()
      expect(updateProps, `${table.key} update body missing — spec layout shifted?`).toBeDefined()
      const create = new Set(Object.keys(createProps as Record<string, unknown>))
      const update = new Set(Object.keys(updateProps as Record<string, unknown>))
      for (const column of table.columns) {
        expect(
          column.createOnly === true,
          `${table.key}.${column.name} createOnly drifts from the spec — rerun pnpm gen:crud-metadata`,
        ).toBe(create.has(column.name) && !update.has(column.name))
      }
    }
  })

  // The exposure tier the UI filters on is generated from the backend's `x-exposure`, which is
  // itself emitted from the TABLE_EXPOSURE map the runtime gate enforces. The /v1 collection path
  // carries it; the legacy collection the resource replays is only a fallback. Drift here
  // means the browser offers a table (or a write) the server will refuse — or hides one it allows.
  it('exposure matches the spec x-exposure for every table', () => {
    for (const table of Object.values(CRUD_TABLES)) {
      const tier =
        dig(spec.paths[table.basePath], 'x-exposure') ??
        (legacySpec ? dig(legacySpec.paths[`/${table.schema}/${table.table}`], 'x-exposure') : undefined)
      expect(tier, `${table.key} has no x-exposure — rerun the backend's openapi:dump`).toBeDefined()
      expect(['owner', 'catalog', 'admin']).toContain(tier)
      expect(
        table.exposure,
        `${table.key} exposure drifts from the spec — rerun pnpm gen:crud-metadata`,
      ).toBe(tier)
    }
  })

  // Spot-check the tiers, so a wholesale mis-classification can't pass the drift test above by
  // being wrong identically on both sides. Since phase 6 openapi.v1.json is the backend's PUBLIC
  // document: every admin-manifest operation is gone from it, so the admin-tier tables
  // (system/audit-events, the access schema) and the catalog tables the console edits
  // (usage/rate-limit-tiers) are not generic CRUD here — the admin console reaches them through
  // @adh-sdk/adh-admin-api. What the public document keeps of the catalog tier is read-only
  // (GET /v1/models, /v1/tool_templates), which is not the CRUD signature; the rate-limit tiers
  // left it entirely in tenant isolation phase 5, as a platform table the admin document serves
  // (GET /usage/rate-limit-tiers). So the only tier left in the generated tables is 'owner'. A catalog or admin
  // table reappearing here means the public document started exposing a write it must not.
  it('spot-checks the exposure tiers the public document keeps', () => {
    expect(CRUD_TABLES['persona/personas']?.exposure).toBe('owner')
    expect(new Set(Object.values(CRUD_TABLES).map((t) => t.exposure))).toEqual(new Set(['owner']))
    for (const key of ['system/audit-events', 'usage/rate-limit-tiers']) {
      expect(CRUD_TABLES[key], `${key} is admin-console only since phase 6`).toBeUndefined()
    }
    // The rate-limit tiers are admin-only since tenant isolation phase 5: not even a read is public.
    expect(spec.paths['/v1/usage/rate_limit_tiers'], 'the tiers are a platform table, admin only').toBeUndefined()
  })

  it('spot-checks persona/personas: id is client-supplied on create only', () => {
    const id = CRUD_TABLES['persona/personas']?.columns.find((c) => c.name === 'id')
    expect(id?.createOnly).toBe(true)
    expect(id?.serverManaged).toBe(false)
  })

  // The legacy billing subscription tables left generic CRUD in phase 5, and the rate-limit tiers
  // that replaced them here left the public document in phase 6, so the shape spot-check reads
  // monitoring/endpoints: a public owner table with every column kind the check covers.
  it('spot-checks monitoring/endpoints shapes (snake_case, unix-second created)', () => {
    const endpoints = CRUD_TABLES['monitoring/endpoints']!
    expect(endpoints, 'monitoring/endpoints missing from the public document').toBeDefined()
    const byName = new Map(endpoints.columns.map((c) => [c.name, c]))
    expect(byName.get('url')?.required).toBe(true)
    expect(byName.get('site_id')?.required).toBe(true)
    expect(byName.get('id')?.serverManaged).toBe(true)
    expect(byName.get('created')?.serverManaged).toBe(true)
    expect(byName.get('created')?.type).toBe('integer')
    expect(byName.get('is_active')?.type).toBe('boolean')
    expect(byName.get('expected_status')?.type).toBe('integer')
    expect(byName.get('expected_body_contains')?.nullable).toBe(true)
  })

  it('keeps the legacy subscription tables out (phase 5: sets replace them)', () => {
    for (const key of [
      'billing/subscription-tiers',
      'billing/subscriptions',
      'billing/tier-entitlements',
    ]) {
      expect(CRUD_TABLES[key], `${key} must not be CRUD-exposed`).toBeUndefined()
    }
  })

  it('keeps policy-excluded tables out (services, attachments, owner-scoped feed, sessions)', () => {
    // Each key MUST be a table in an allowed (hub-exposed) schema that policy
    // nonetheless excludes — otherwise the assertion is vacuous (a key in a
    // non-allowlisted schema can never appear regardless of policy). content,
    // personal, persona, and customer are all in allowed-schemas.json.
    for (const key of [
      'persona/services', // holds a plaintext api_key
      'content/attachments', // object-lifecycle owned by the storage route
      'content/markdown', // append-only versioned storage; hand-written REST surface
      'content/feed', // owner-scoped activity feed (peer read/forge otherwise)
      'customer/auth-methods',
      'customer/sessions',
      'customer/contact-methods', // verification + 2FA stores (code/credential material)
      'customer/verification-codes',
      'customer/totp-credentials',
      'customer/webauthn-credentials',
      'customer/recovery-codes',
    ]) {
      expect(CRUD_TABLES[key], `${key} must not be CRUD-exposed`).toBeUndefined()
    }
  })

  // Composite-PK tables. The only ones were usage/principal-tiers (scope+principal_id) and
  // usage/usage-counters (scope+principal_id+period_start), and both are admin tables that left
  // the public document in phase 6 — so today it has none, and this says so rather than passing
  // over an empty list. The client still handles any arity (buildItemPath/rowKey walk pkParams in
  // order — only CrudDataView's cross-ecosystem move is single-pk gated, by design), and the
  // param-match test above proves every pkParam is a real row column whatever the arity. When a
  // composite-key table reaches the public document, update the expected list and the loop below
  // checks it.
  it('composite-PK tables key on real row columns (none in the public document)', () => {
    const composite = Object.values(CRUD_TABLES).filter((t) => t.pkParams.length > 1)
    expect(
      composite.map((t) => t.key),
      'a composite-key table reached the public document — list it here',
    ).toEqual([])
    for (const table of composite) {
      const names = new Set(table.columns.map((c) => c.name))
      for (const param of table.pkParams) {
        expect(names.has(param), `${table.key} pk param ${param} must be a column`).toBe(true)
      }
    }
  })

  // Lockstep gate (half 1 of 2; the other half lives in the hub's
  // feature-routes.test.ts). allowed-schemas.json is hand-maintained alongside the
  // hub's feature schemas[]; a schema rename must touch both. This catches a STALE
  // or TYPO'd allowlist entry — one that exposes no generic-CRUD table at all (e.g.
  // a pre-rename name left behind) — which would otherwise generate nothing and
  // pass silently because no feature happens to reference it.
  it('every allowed schema exposes at least one generic-CRUD table', () => {
    for (const schema of ALLOWED_SCHEMAS) {
      expect(
        CRUD_SCHEMAS.has(schema),
        `'${schema}' is in allowed-schemas.json but exposes no CRUD table — a stale/typo allowlist entry (rename it or remove it)`,
      ).toBe(true)
    }
  })
})
