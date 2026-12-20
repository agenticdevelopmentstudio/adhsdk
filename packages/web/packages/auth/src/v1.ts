'use client'

// The /v1 wire conventions every adh client shares, in the lowest tier that holds an
// HTTP client (this package's authed fetch). adh's /v1 API is shaped after Stripe's:
//
//   * a collection answers `{object: 'list', data, has_more, url}`, paged by `limit`
//     (1–100), `starting_after` and `ending_before` (an object id);
//   * a DELETE answers 200 with a tombstone `{id, object, deleted: true}`;
//   * `created`/`updated` are unix seconds; every other timestamp stays an ISO string;
//   * `include[]` folds a sub-resource into the read (`GET /v1/account?include[]=x`).
//
// `listAllV1` is the ONE place that walks a collection to its end — a caller that
// needs every row calls it rather than looping `starting_after` itself.

import { authedJson, responseError } from './client'
import { apiUrl } from './api-base'

/** The /v1 collection envelope. */
export interface V1List<T> {
  object: 'list'
  data: T[]
  has_more: boolean
  url: string
}

/** What a /v1 DELETE answers. */
export interface V1Deleted {
  id: string
  object: string
  deleted: true
}

/** The widest page /v1 serves. */
export const V1_PAGE_MAX = 100

type QueryValue = string | number | boolean | null | undefined | readonly (string | number)[]

/**
 * `url` with `params` appended to its query string. `null`/`undefined` values are
 * dropped; an array repeats its key (`include[]=a&include[]=b`). A key already in
 * `url` is replaced, so a cursor can be advanced on a URL that carries one.
 */
export function withV1Query(url: string, params: Record<string, QueryValue>): string {
  const hashAt = url.indexOf('#')
  const hash = hashAt >= 0 ? url.slice(hashAt) : ''
  const noHash = hashAt >= 0 ? url.slice(0, hashAt) : url
  const qAt = noHash.indexOf('?')
  const path = qAt >= 0 ? noHash.slice(0, qAt) : noHash
  const search = new URLSearchParams(qAt >= 0 ? noHash.slice(qAt + 1) : '')
  for (const [key, value] of Object.entries(params)) {
    if (value === undefined || value === null) continue
    search.delete(key)
    if (Array.isArray(value)) for (const v of value) search.append(key, String(v))
    else search.set(key, String(value))
  }
  const qs = search.toString()
  return `${path}${qs ? `?${qs}` : ''}${hash}`
}

function defaultCursor(row: unknown): string | undefined {
  if (row && typeof row === 'object' && 'id' in row) {
    const id = (row as { id: unknown }).id
    if (typeof id === 'string' || typeof id === 'number') return String(id)
  }
  return undefined
}

export interface ListAllV1Options {
  /** The cursor a row pages by; defaults to its `id`. */
  cursorOf?: (row: unknown) => string | undefined
}

/**
 * Every row of a /v1 collection: fetches `limit=100` pages, advancing
 * `starting_after` to the last row's id while `has_more`. `url` may carry its own
 * filters; `init` is passed to each page's request (GET).
 *
 * A page whose last row has no id while `has_more` is still true cannot be advanced
 * (the gateway pages by id), so that throws rather than returning a silently
 * truncated list.
 */
export async function listAllV1<T>(
  url: string,
  init: RequestInit = {},
  opts: ListAllV1Options = {},
): Promise<T[]> {
  return walkV1<T>(url, (page) => authedJson<V1List<T>>(page, init), opts)
}

/**
 * {@link listAllV1} for a public collection: the same paging, but each page is read with
 * {@link publicJson}, so no caller's token is sent. A public path must not depend on who is
 * signed in, and a site whose token the gateway refuses on that path would otherwise be
 * refused there on every page.
 */
export async function listAllPublicV1<T>(
  url: string,
  init: RequestInit = {},
  opts: ListAllV1Options = {},
): Promise<T[]> {
  return walkV1<T>(url, (page) => publicJson<V1List<T>>(page, init), opts)
}

async function walkV1<T>(
  url: string,
  readPage: (pageUrl: string) => Promise<V1List<T>>,
  opts: ListAllV1Options,
): Promise<T[]> {
  const cursorOf = opts.cursorOf ?? defaultCursor
  const rows: T[] = []
  let after: string | undefined
  for (;;) {
    const page = await readPage(withV1Query(url, { limit: V1_PAGE_MAX, starting_after: after }))
    const data = Array.isArray(page?.data) ? page.data : []
    rows.push(...data)
    if (!page?.has_more || data.length === 0) return rows
    const next = cursorOf(data[data.length - 1])
    if (next === undefined) {
      throw new Error(`${url}: has_more is set but the last row carries no id to page from`)
    }
    after = next
  }
}

/**
 * A JSON request that sends no authorization: for a public endpoint, or one whose credential
 * rides in the request itself (an emailed link's token). A body is sent as JSON. Throws
 * `AuthHttpError` on a non-ok response, as the authed helpers do, and a plain `Error` on a 204,
 * which has no body to parse.
 */
export async function publicJson<T>(url: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers)
  // A public read never carries a bearer, not even one a caller passed in by hand.
  headers.delete('authorization')
  if (init.body != null && !headers.has('content-type')) headers.set('content-type', 'application/json')
  const res = await fetch(apiUrl(url), { ...init, headers })
  if (!res.ok) throw await responseError(res, `HTTP ${res.status}`)
  if (res.status === 204) throw new Error('Unexpected empty response (204 No Content); publicJson is for endpoints that return a body')
  return (await res.json()) as T
}

/**
 * The header a site's token rides in on a signed-out read of the token-gated routes (the flags,
 * the server bags, the AI catalog, the shared themes). adhbackend's `requireReadToken` reads it
 * only when no valid bearer is present, so it is for signed-out reads: a signed-in read sends the
 * user's bearer instead, never this in its place.
 */
export const SITE_TOKEN_HEADER = 'X-ADH-Site-Token'

/**
 * `init` with the site's token in {@link SITE_TOKEN_HEADER}, for a {@link publicJson} /
 * {@link listAllPublicV1} read. The token is the one the site configures (never a constant in
 * the toolkit); an empty or blank token throws rather than sending an empty header, so a caller
 * with no token decides what that means before it asks.
 */
export function withSiteToken(init: RequestInit, siteToken: string): RequestInit {
  const token = siteToken.trim()
  if (token === '') throw new Error('withSiteToken: the site token is empty')
  const headers = new Headers(init.headers)
  headers.set(SITE_TOKEN_HEADER, token)
  return { ...init, headers }
}

/** The site's token from its environment, `NEXT_PUBLIC_ADH_SITE_TOKEN`: the one configuration
 *  entry per site, read where Next inlines `NEXT_PUBLIC_*` at build. Blank reads as unset. */
export function siteTokenFromEnv(): string | undefined {
  const token = process.env.NEXT_PUBLIC_ADH_SITE_TOKEN?.trim()
  return token ? token : undefined
}

/** One page of a /v1 collection, unwrapped: its rows and whether more follow. */
export async function listV1Page<T>(
  url: string,
  init: RequestInit = {},
): Promise<{ data: T[]; hasMore: boolean }> {
  const page = await authedJson<V1List<T>>(url, init)
  return { data: Array.isArray(page?.data) ? page.data : [], hasMore: page?.has_more === true }
}

/** A /v1 unix-second timestamp (`created`, `updated`) as an ISO string. */
export function unixToIso(seconds: number): string
export function unixToIso(seconds: number | null | undefined): string | null
export function unixToIso(seconds: number | null | undefined): string | null {
  if (seconds === null || seconds === undefined || !Number.isFinite(seconds)) return null
  return new Date(seconds * 1000).toISOString()
}

/** An ISO timestamp as /v1 unix seconds — for a filter or a body that takes one. */
export function isoToUnix(iso: string): number {
  return Math.floor(Date.parse(iso) / 1000)
}
