'use client'

// The manager's calls on ADH sites (ADH Sites phase 8), against the backend's native routes through
// the hub's `/api/:path*` rewrite, as ./site-client.ts reads them:
//
//   an ecosystem's sites     /api/ecosystem/sites/<ecosystemId>[/<slug>[/…]]
//   its address handle       /api/ecosystem/sites/<ecosystemId>/address
//   an owner's sites         /api/sites/<owner>             (the signed-in visitor's list)
//                            /api/public/sites/<owner>      (the anonymous visitor's list, phase 10)
//
// Every call goes through `authedJson`, with two exceptions. The anonymous owner list goes through
// `publicJson`, which never sends a bearer (as ./site-client.ts's `siteJson` does). The bodiless
// deletes (a site, a data document, a file) go through `authedRequest`, so a 204 is a success.
// Every path segment is encoded. Shapes in ./wire.ts.

import { publicJson } from '@adh-sdk/auth/client'
import { authedJson, authedRequest, httpStatus, withV1Query } from '../http'
import { putPresigned } from '../presigned-put'
import { isSiteReaderSignedIn } from './site-client'
import type {
  AdhManagedSite,
  AdhManagedSiteCreate,
  AdhManagedSitesPage,
  AdhManagedSiteUpdate,
  AdhOwnerSite,
  AdhOwnerSitesPage,
  AdhSiteEcosystemAddress,
  AdhSiteFile,
  AdhSitesSettings,
  AdhSiteState,
  AdhSiteUploadStart,
  AdhSiteValidation,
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

/** One GET of a JSON body: `authedJson`, or `publicJson` for an anonymous read. */
type JsonReader = <T>(url: string, init?: RequestInit) => Promise<T>

/** Every page of a cursor list, followed until `nextCursor` is null, each page read by `read`. */
async function readAllPages<Row>(
  path: string,
  query: Record<string, string | number | undefined>,
  read: JsonReader = authedJson,
): Promise<Row[]> {
  const out: Row[] = []
  let cursor: string | undefined
  for (;;) {
    const url = withV1Query(path, { ...query, limit: SITES_PAGE_LIMIT, cursor })
    const page = await read<{ sites?: Row[]; nextCursor?: string | null }>(url, {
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

/**
 * How the ecosystem is named in its sites' addresses: `/<handle>/sites/<slug>`. The backend gives
 * an ecosystem that has none its handle on this read.
 */
export async function fetchSiteEcosystemAddress(
  ecosystemId: string,
): Promise<AdhSiteEcosystemAddress> {
  const body = await authedJson<{ address: AdhSiteEcosystemAddress }>(
    `${ecosystemSitesPath(ecosystemId)}/address`,
    { cache: 'no-store' },
  )
  return body.address
}

/**
 * Change the ecosystem's handle, which moves every one of its sites to `/<handle>/sites/<slug>`.
 * Answers the address as saved. A 409 `handle_taken` when a workspace or another ecosystem has the
 * handle; a 422 `invalid_handle`, `handle_reserved`, or `address_fixed` (a workspace's own
 * ecosystem, named by its workspace).
 */
export async function saveSiteEcosystemAddress(
  ecosystemId: string,
  handle: string,
): Promise<AdhSiteEcosystemAddress> {
  const body = await authedJson<{ address: AdhSiteEcosystemAddress }>(
    `${ecosystemSitesPath(ecosystemId)}/address`,
    jsonInit('PUT', { handle }),
  )
  return body.address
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
 * Signed out, the anonymous twin `/api/public/sites/<owner>` through `publicJson`, without a
 * token: only the owner's active public sites.
 */
export function fetchOwnerSites(
  owner: string,
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<AdhOwnerSite[]> {
  const handle = encodeURIComponent(owner)
  return signedIn
    ? readAllPages<AdhOwnerSitesPage['sites'][number]>(`/api/sites/${handle}`, {})
    : readAllPages<AdhOwnerSitesPage['sites'][number]>(
        `/api/public/sites/${handle}`,
        {},
        publicJson,
      )
}

/** Create a site (201). Answers the site as created. */
export async function createManagedSite(
  ecosystemId: string,
  body: AdhManagedSiteCreate,
): Promise<AdhManagedSite> {
  const res = await authedJson<{ site: AdhManagedSite }>(
    ecosystemSitesPath(ecosystemId),
    jsonInit('POST', body),
  )
  return res.site
}

/**
 * Check a site document against the backend's validator. Answers 200 either way: `valid`, or the
 * faults it found.
 */
export function validateManagedSiteDocument(
  ecosystemId: string,
  document: unknown,
): Promise<AdhSiteValidation> {
  return authedJson<AdhSiteValidation>(
    `${ecosystemSitesPath(ecosystemId)}/validate`,
    jsonInit('POST', { document }),
  )
}

/** Delete one file of a site, pending or ready. Allowed in any state. */
export async function deleteManagedSiteFile(
  ecosystemId: string,
  slug: string,
  fileId: string,
): Promise<void> {
  // Bodiless, so `authedRequest`: a 204 is a success (as phase 8's review settled for DELETEs).
  await authedRequest(
    `${managedSitePath(ecosystemId, slug)}/files/${encodeURIComponent(fileId)}`,
    jsonInit('DELETE'),
  )
}

export interface UploadManagedSiteFileOptions {
  /** The name under `/files/`. Defaults to the file's own name. */
  name?: string
  /**
   * The content type to store the file under, sent to start and on the PUT. Defaults to the
   * file's own type, or `application/octet-stream` when it has none.
   */
  contentType?: string
  /** Follows the bytes' PUT: `(loaded, total)`. */
  onProgress?: (loaded: number, total: number) => void
  /** Cancels the PUT (the pending file is then deleted). */
  signal?: AbortSignal
}

/**
 * Upload one file to a site at `/files/<name>`, in three calls: start (a pending file and a
 * presigned PUT URL), the PUT of the bytes with progress, then complete. When the PUT fails or is
 * aborted the pending file is deleted (that delete's own failure is ignored) and the PUT's error
 * rethrown, as the CLI's `files upload` does.
 *
 * When complete fails with an HTTP status, the server answered without completing (a 5xx rolls
 * back, `409 file_not_uploaded` leaves the file pending, a 413 has already deleted it), so the
 * pending file is deleted the same way, since it would otherwise hold one of the site's file
 * slots until the backend reaps it a day later, and complete's error rethrown. When complete fails
 * with no status (the network dropped), nothing is deleted: the server may have completed the
 * file, replacing an older ready file at that path, and deleting it would lose both. The backend's
 * reaper clears it if it is still pending. Answers the completed file, which carries no `url`.
 */
export async function uploadManagedSiteFile(
  ecosystemId: string,
  slug: string,
  file: File,
  opts: UploadManagedSiteFileOptions = {},
): Promise<Omit<AdhSiteFile, 'url'>> {
  const filesPath = `${managedSitePath(ecosystemId, slug)}/files`
  const contentType = opts.contentType || file.type || 'application/octet-stream'
  const started = await authedJson<AdhSiteUploadStart>(
    filesPath,
    jsonInit('POST', {
      path: `/files/${opts.name ?? file.name}`,
      contentType,
      sizeBytes: file.size,
    }),
  )
  const fileId = started.file.id
  try {
    await putPresigned(started.uploadUrl, file, {
      contentType,
      onProgress: opts.onProgress,
      signal: opts.signal,
    })
  } catch (err) {
    await deleteManagedSiteFile(ecosystemId, slug, fileId).catch(() => undefined)
    throw err
  }
  try {
    const done = await authedJson<{ file: Omit<AdhSiteFile, 'url'> }>(
      `${filesPath}/${encodeURIComponent(fileId)}/complete`,
      jsonInit('POST'),
    )
    return done.file
  } catch (err) {
    if (httpStatus(err) !== undefined) {
      await deleteManagedSiteFile(ecosystemId, slug, fileId).catch(() => undefined)
    }
    throw err
  }
}

/**
 * The backend's machine-readable refusal code on a thrown error (`slug_taken`, `file_too_large`,
 * `quota_exceeded`, `invalid_file_path`, `site_not_active`, …), when it carries one.
 */
export function siteRefusalCode(err: unknown): string | undefined {
  const code = (err as { code?: unknown } | null)?.code
  return typeof code === 'string' ? code : undefined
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
