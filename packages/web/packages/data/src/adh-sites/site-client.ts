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

import { publicJson } from '@adh-sdk/auth/client'
import { authedJson, httpStatus, readAccessToken, withV1Query } from '../http'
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
 * The site's files, each with a URL presigned for 15 minutes. A backend with no file storage
 * answers 503 `storage_unavailable`, which reads as no files.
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
