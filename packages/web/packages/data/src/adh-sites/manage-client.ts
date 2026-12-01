'use client'

// The manager's calls on ADH sites (ADH Sites phase 8), against the backend's native routes through
// the hub's `/api/:path*` rewrite, as ./site-client.ts reads them:
//
//   an ecosystem's sites     /api/ecosystem/sites/<ecosystemId>[/<slug>[/…]]
//   an owner's sites         /api/sites/<owner>             (the signed-in visitor's list)
//
// Every call goes through `authedJson`, except the two bodiless deletes, which go through
// `authedRequest` so a 204 is a success. Every path segment is encoded. Shapes in ./wire.ts.

import { authedJson, authedRequest, httpStatus, withV1Query } from '../http'
import type {
  AdhManagedSite,
  AdhManagedSitesPage,
  AdhManagedSiteUpdate,
  AdhOwnerSite,
  AdhOwnerSitesPage,
  AdhSitesSettings,
  AdhSiteState,
} from './wire'

/** The backend's page maximum for both lists. */
const SITES_PAGE_LIMIT = 200

function ecosystemSitesPath(ecosystemId: string): string {
  return `/api/ecosystem/sites/${encodeURIComponent(ecosystemId)}`
}

function managedSitePath(ecosystemId: string, slug: string): string {
  return `${ecosystemSitesPath(ecosystemId)}/${encodeURIComponent(slug)}`
}

/** `init` with a JSON body. */
function jsonInit(method: string, body?: unknown): RequestInit {
  return body === undefined
    ? { method, cache: 'no-store' }
    : { method, cache: 'no-store', body: JSON.stringify(body) }
}

/** Every page of a cursor list, followed until `nextCursor` is null. */
async function readAllPages<Row>(
  path: string,
  query: Record<string, string | number | undefined>,
): Promise<Row[]> {
  const out: Row[] = []
  let cursor: string | undefined
  for (;;) {
    const url = withV1Query(path, { ...query, limit: SITES_PAGE_LIMIT, cursor })
    const page = await authedJson<{ sites?: Row[]; nextCursor?: string | null }>(url, {
      cache: 'no-store',
    })
    out.push(...(page.sites ?? []))
    if (!page.nextCursor) return out
    cursor = page.nextCursor
  }
}

export interface FetchManagedSitesOptions {
  /** One state only. Without it, the backend lists active and inactive sites. */
  state?: AdhSiteState
}

/** Every site of an ecosystem (every page), in the backend's order. */
export function fetchManagedSites(
  ecosystemId: string,
  opts: FetchManagedSitesOptions = {},
): Promise<AdhManagedSite[]> {
  return readAllPages<AdhManagedSitesPage['sites'][number]>(ecosystemSitesPath(ecosystemId), {
    state: opts.state,
  })
}

/** One site, with its document. */
export async function fetchManagedSite(ecosystemId: string, slug: string): Promise<AdhManagedSite> {
  const body = await authedJson<{ site: AdhManagedSite }>(managedSitePath(ecosystemId, slug), {
    cache: 'no-store',
  })
  return body.site
}

/** Change a site's fields. Answers the site as it now is. */
export async function updateManagedSite(
  ecosystemId: string,
  slug: string,
  patch: AdhManagedSiteUpdate,
): Promise<AdhManagedSite> {
  const body = await authedJson<{ site: AdhManagedSite }>(
    managedSitePath(ecosystemId, slug),
    jsonInit('PATCH', patch),
  )
  return body.site
}

/** Move a site to a state: activate, inactivate, archive or restore. */
export async function setManagedSiteState(
  ecosystemId: string,
  slug: string,
  state: AdhSiteState,
): Promise<AdhManagedSite> {
  const body = await authedJson<{ site: AdhManagedSite }>(
    `${managedSitePath(ecosystemId, slug)}/state`,
    jsonInit('POST', { state }),
  )
  return body.site
}

/** Restart an active site's inactivity clock. */
export async function extendManagedSite(ecosystemId: string, slug: string): Promise<AdhManagedSite> {
  const body = await authedJson<{ site: AdhManagedSite }>(
    `${managedSitePath(ecosystemId, slug)}/extend`,
    jsonInit('POST'),
  )
  return body.site
}

/** Delete a site, with its data, logs and files. */
export async function deleteManagedSite(ecosystemId: string, slug: string): Promise<void> {
  await authedRequest(managedSitePath(ecosystemId, slug), jsonInit('DELETE'))
}

/** The ecosystem's Sites settings. */
export async function fetchSitesSettings(ecosystemId: string): Promise<AdhSitesSettings> {
  const body = await authedJson<{ settings: AdhSitesSettings }>(
    `${ecosystemSitesPath(ecosystemId)}/settings`,
    { cache: 'no-store' },
  )
  return body.settings
}

/** Save the ecosystem's Sites settings. Answers them as saved. */
export async function saveSitesSettings(
  ecosystemId: string,
  settings: AdhSitesSettings,
): Promise<AdhSitesSettings> {
  const body = await authedJson<{ settings: AdhSitesSettings }>(
    `${ecosystemSitesPath(ecosystemId)}/settings`,
    jsonInit('PUT', settings),
  )
  return body.settings
}

/** Delete one data document of a site. */
export async function clearManagedSiteData(
  ecosystemId: string,
  slug: string,
  key: string,
): Promise<void> {
  await authedRequest(
    `${managedSitePath(ecosystemId, slug)}/data/${encodeURIComponent(key)}`,
    jsonInit('DELETE'),
  )
}

/**
 * Every site an owner's handle shows the caller (every page): active sites it may see, and the
 * inactive sites of ecosystems it manages (adhbackend `visitorSiteListQuerySchema`, no `state`).
 */
export function fetchOwnerSites(owner: string): Promise<AdhOwnerSite[]> {
  return readAllPages<AdhOwnerSitesPage['sites'][number]>(
    `/api/sites/${encodeURIComponent(owner)}`,
    {},
  )
}

/**
 * Whether an error is the Sites feature guard: `404 feature_not_enabled` (Sites is not turned on
 * for the ecosystem) or `403 feature_removed` (it was removed).
 */
export function isSitesFeatureOff(err: unknown): boolean {
  const status = httpStatus(err)
  const code = (err as { code?: unknown } | null)?.code
  return (
    (status === 404 && code === 'feature_not_enabled') ||
    (status === 403 && code === 'feature_removed')
  )
}
