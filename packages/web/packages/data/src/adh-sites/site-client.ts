'use client'

// The reads a site renderer makes, against the backend's native routes through the hub's
// `/api/:path*` rewrite, as ../product-sites/product-site.ts does, not `/api/v1`. The `/v1` map
// folds the anonymous and the signed-in visitor routes into one path and picks between them by a
// rule the client cannot see; the native routes say which one is meant.
//
//   a visitor with a token   /api/sites/<owner>/<slug>
//   a visitor without one    /api/public/sites/<owner>/<slug>
//   a manager                /api/ecosystem/sites/<ecosystemId>/<slug>
//
// Each answers the same shapes (adhbackend `lib/sites/wire.ts` is shared). A signed-in or manager
// read goes through `authedJson`; an anonymous one through `publicJson`, which never sends a
// bearer.

import { authedFetch, publicJson, responseError } from '@adh-sdk/auth/client'
import { apiUrl, authedJson, httpStatus, readAccessToken, withV1Query } from '../http'
import type {
  AdhSiteDataResponse,
  AdhSiteFile,
  AdhSiteFilesResponse,
  AdhSiteLogLine,
  AdhSiteLogStream,
  AdhSiteLogLinesResponse,
  AdhSiteLogStreamsResponse,
  AdhSiteRecord,
  AdhSiteResponse,
  AdhSiteTarget,
} from './wire'

/** Whether this browser holds an access token now. False on the server. */
export function isSiteReaderSignedIn(): boolean {
  if (typeof window === 'undefined') return false
  try {
    return Boolean(readAccessToken())
  } catch {
    return false
  }
}

/**
 * The route a target's reads hang off. `signedIn` picks between the two visitor twins; a manager
 * is always signed in, so it is ignored there. Each segment is encoded.
 */
export function siteBasePath(target: AdhSiteTarget, signedIn: boolean): string {
  const slug = encodeURIComponent(target.slug)
  if (target.kind === 'manager') {
    return `/api/ecosystem/sites/${encodeURIComponent(target.ecosystemId)}/${slug}`
  }
  const owner = encodeURIComponent(target.owner)
  return signedIn ? `/api/sites/${owner}/${slug}` : `/api/public/sites/${owner}/${slug}`
}

/** Whether a target's reads carry the bearer. */
export function siteReadIsAuthed(target: AdhSiteTarget, signedIn: boolean): boolean {
  return target.kind === 'manager' || signedIn
}

function siteJson<T>(target: AdhSiteTarget, signedIn: boolean, path: string): Promise<T> {
  const url = `${siteBasePath(target, signedIn)}${path}`
  const init: RequestInit = { cache: 'no-store' }
  return siteReadIsAuthed(target, signedIn) ? authedJson<T>(url, init) : publicJson<T>(url, init)
}

/** The site, with its document. */
export async function fetchSite(
  target: AdhSiteTarget,
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<AdhSiteRecord> {
  const body = await siteJson<AdhSiteResponse>(target, signedIn, '')
  return body.site
}

/** The site's data: the values by key, and each document's metadata. */
export async function fetchSiteData(
  target: AdhSiteTarget,
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<AdhSiteDataResponse> {
  const body = await siteJson<AdhSiteDataResponse>(target, signedIn, '/data')
  return { data: body.data ?? {}, documents: body.documents ?? [] }
}

/** The site's log streams and their cursors. */
export async function fetchSiteLogStreams(
  target: AdhSiteTarget,
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<AdhSiteLogStream[]> {
  const body = await siteJson<AdhSiteLogStreamsResponse>(target, signedIn, '/logs')
  return body.streams ?? []
}

export interface FetchSiteLogLinesOptions {
  /** Only lines after this seq. Without it, the newest `limit` lines. */
  after?: number
  /** At most this many lines: the backend's default is 500 and its maximum 1000. */
  limit?: number
}

/** A stream's lines, oldest first. */
export async function fetchSiteLogLines(
  target: AdhSiteTarget,
  stream: string,
  opts: FetchSiteLogLinesOptions = {},
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<AdhSiteLogLine[]> {
  const path = withV1Query(`/logs/${encodeURIComponent(stream)}`, {
    after: opts.after,
    limit: opts.limit,
  })
  const body = await siteJson<AdhSiteLogLinesResponse>(target, signedIn, path)
  return body.lines ?? []
}

/**
 * The site's files, each addressed by `id` on the content route (`…/files/<id>/content`). A backend
 * with no file storage answers 503 `storage_unavailable`, which reads as no files.
 */
export async function fetchSiteFiles(
  target: AdhSiteTarget,
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<AdhSiteFile[]> {
  try {
    const body = await siteJson<AdhSiteFilesResponse>(target, signedIn, '/files')
    return body.files ?? []
  } catch (err) {
    if (httpStatus(err) === 503 && (err as { code?: unknown }).code === 'storage_unavailable') {
      return []
    }
    throw err
  }
}

/** What decides which route serves a site's file bytes: its visibility, state and address. */
export type AdhSiteFileReadSite = Pick<AdhSiteRecord, 'visibility' | 'state' | 'address'>

/**
 * Whether a site's files are read from the anonymous public route by every reader (anonymous,
 * signed-in and the manager): an active public site. The route needs no bearer, so a plain
 * `<img src>` loads from it. Every other site's bytes need the bearer (`fetchSiteFileContent`).
 */
export function siteFilesArePublic(site: Pick<AdhSiteRecord, 'visibility' | 'state'>): boolean {
  return site.visibility === 'public' && site.state === 'active'
}

/**
 * The public route's base for an active public site's files, `/api/public/sites/<owner>/<site>`
 * (a file is `<base>/files/<id>/content`), from the site's address, else the visitor target's
 * owner and slug. Null for any other site, and for a manager's site with no address (nothing names
 * its owner).
 */
export function sitePublicFileBasePath(target: AdhSiteTarget, site: AdhSiteFileReadSite): string | null {
  if (!siteFilesArePublic(site)) return null
  const owner = site.address?.ecosystem ?? (target.kind === 'visitor' ? target.owner : undefined)
  if (!owner) return null
  const slug = site.address?.site ?? target.slug
  return `/api/public/sites/${encodeURIComponent(owner)}/${encodeURIComponent(slug)}`
}

/**
 * The types a site file may be shown inline as: the backend's allowlist, mirrored
 * (adhbackend `src/adh/src/lib/sites/fileBytes.ts`, `INLINE_CONTENT_TYPES`). Images a browser only
 * paints (never SVG, which can carry script), plain text, audio, video and JSON. Every other type
 * is one the backend sends as an attachment. An allowlist, so a type nobody thought of is not shown.
 */
const INLINE_SITE_FILE_TYPES: ReadonlySet<string> = new Set([
  'image/png',
  'image/jpeg',
  'image/gif',
  'image/webp',
  'image/avif',
  'image/bmp',
  'image/x-icon',
  'image/vnd.microsoft.icon',
  'text/plain',
  'text/csv',
  'application/json',
  'application/octet-stream',
  'audio/mpeg',
  'audio/mp4',
  'audio/ogg',
  'audio/wav',
  'audio/webm',
  'video/mp4',
  'video/ogg',
  'video/webm',
])

/**
 * Whether a site file of `contentType` may be shown inline, as the backend decides it
 * (`isInlineContentType`): its essence (parameters and case ignored) is on the allowlist. A value
 * naming more than one type (`text/plain, text/html`, which a browser reads as its last) has no
 * single essence on the list, so it is not; nor is a missing type.
 */
export function isInlineSiteFileType(contentType: string | null | undefined): boolean {
  const essence = (contentType ?? '').split(';')[0]?.trim().toLowerCase() ?? ''
  return INLINE_SITE_FILE_TYPES.has(essence)
}

/**
 * One site file's bytes, read by id from the reader's own content route
 * (`…/<site>/files/<id>/content`: the manager's, the signed-in visitor's, or the public one), with
 * the bearer when the read carries one (`siteReadIsAuthed`). Answers a Blob of the response's type
 * when that type is one that may be shown inline (`isInlineSiteFileType`), and of
 * `application/octet-stream` for every other type: a blob URL is served from the host's origin
 * without the backend's sandbox, so HTML or SVG must never render as a page there. The choice reads
 * only `Content-Type`, which a cross-origin response always exposes; `Content-Disposition` is not
 * CORS-safelisted and may be unreadable. A refusal throws `AuthHttpError`.
 */
export async function fetchSiteFileContent(
  target: AdhSiteTarget,
  fileId: string,
  signedIn: boolean = isSiteReaderSignedIn(),
): Promise<Blob> {
  const url = `${siteBasePath(target, signedIn)}/files/${encodeURIComponent(fileId)}/content`
  let res: Response
  if (siteReadIsAuthed(target, signedIn)) {
    res = await authedFetch(url, { cache: 'no-store' })
  } else {
    res = await fetch(apiUrl(url), { cache: 'no-store' })
    if (!res.ok) throw await responseError(res, `HTTP ${res.status}`)
  }
  const contentType = res.headers.get('content-type')
  const type = contentType !== null && isInlineSiteFileType(contentType) ? contentType : 'application/octet-stream'
  const bytes = await res.blob()
  return bytes.type === type ? bytes : new Blob([bytes], { type })
}
