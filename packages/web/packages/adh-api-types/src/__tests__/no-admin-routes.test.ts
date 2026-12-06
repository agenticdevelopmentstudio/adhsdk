import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { describe, expect, it } from 'vitest'
import { ADH_SPEC_PATH, loadAdhSpec, skipNotice } from './adh-spec'

// The public /v1 document must not stand in for an admin route. Each /v1 operation says which
// legacy route it replaces (`Replaces <METHOD> <path>` in its description); an admin route keeps
// its legacy address and lives in the admin document (adh-admin-api's tracked
// openapi.admin.json), so a /v1 operation that names one would publish an admin call to every
// hub site. This gate reads both tracked documents and names any such operation.

type Operation = { description?: string }
type Spec = { paths: Record<string, Record<string, Operation>> }

const METHODS = new Set(['get', 'post', 'put', 'patch', 'delete'])
const ADMIN_SPEC = fileURLToPath(new URL('../../../adh-admin-api/openapi.admin.json', import.meta.url))

/** `{slug}` and `{id}` (or `:id`) are the same segment: compare paths with their parameters blanked. */
const shape = (path: string): string =>
  (path.split('?')[0] ?? '')
    .replace(/^\/api(?=\/)/, '')
    .replace(/\{[^}]*\}|:\w+/g, '{}')
    .replace(/[.]+$/, '')

/**
 * Every `METHOD path` a description says its operation replaces. A Replaces clause may name
 * several routes (`Replaces GET /ecosystem/feature-flags/{id}, GET /system/feature-flags.`); it
 * runs to the end of its sentence.
 */
export function replacedRoutes(description: string): Array<[string, string]> {
  const routes: Array<[string, string]> = []
  for (const [, clause] of description.matchAll(/Replaces\s+(.*?)(?:\.(?:\s|$)|\n|$)/g)) {
    for (const [, verb, legacy] of (clause ?? '').matchAll(/\b(GET|POST|PUT|PATCH|DELETE)\s+`?([^\s`,;)]+)/g)) {
      if (verb && legacy) routes.push([verb, legacy])
    }
  }
  return routes
}

/** Every `/v1` operation (as `METHOD path`) whose Replaces line names an operation of `admin`. */
function replacingAdmin(v1: Spec, admin: Spec): string[] {
  const adminOps = new Set<string>()
  for (const [path, ops] of Object.entries(admin.paths)) {
    for (const method of Object.keys(ops)) {
      if (METHODS.has(method)) adminOps.add(`${method.toUpperCase()} ${shape(path)}`)
    }
  }
  const hits: string[] = []
  for (const [path, ops] of Object.entries(v1.paths)) {
    for (const [method, op] of Object.entries(ops)) {
      if (!METHODS.has(method)) continue
      for (const [verb, legacy] of replacedRoutes(op.description ?? '')) {
        if (adminOps.has(`${verb} ${shape(legacy)}`)) {
          hits.push(`${method.toUpperCase()} ${path} replaces admin ${verb} ${legacy}`)
        }
      }
    }
  }
  return hits
}

describe('the public document holds no admin route', () => {
  it('no /v1 operation replaces an admin route', () => {
    if (!ADH_SPEC_PATH) {
      skipNotice('no-admin-routes')
      return
    }
    const admin = JSON.parse(readFileSync(ADMIN_SPEC, 'utf8')) as Spec
    expect(Object.keys(admin.paths).length).toBeGreaterThan(0)
    expect(replacingAdmin(loadAdhSpec<Spec>(), admin)).toEqual([])
  })

  it('the check finds a planted admin operation', () => {
    const admin: Spec = {
      paths: { '/oauth/clients/{slug}': { get: {}, patch: {} }, '/usage/rates': { get: {} } },
    }
    const v1: Spec = {
      paths: {
        '/v1/oauth/clients/{id}': { get: { description: 'Read one client. Replaces GET /oauth/clients/{id}.' } },
        '/v1/accounts': { get: { description: 'Replaces GET /accounts.' } },
        '/v1/usage/rates': {
          get: { description: 'Lists the rates. Replaces GET /ecosystem/usage-rates/{id}, GET /usage/rates.' },
        },
      },
    }
    expect(replacingAdmin(v1, admin)).toEqual([
      'GET /v1/oauth/clients/{id} replaces admin GET /oauth/clients/{id}',
      'GET /v1/usage/rates replaces admin GET /usage/rates',
    ])
  })

  it('reads every route a Replaces clause names, and nothing past its sentence', () => {
    expect(
      replacedRoutes('Replaces GET /ecosystem/feature-flags/{id}, GET /system/feature-flags. Then GET /later.'),
    ).toEqual([
      ['GET', '/ecosystem/feature-flags/{id}'],
      ['GET', '/system/feature-flags'],
    ])
  })
})
