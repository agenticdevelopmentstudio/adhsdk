'use client'

import { apiUrl } from './api-base'
import { asEndpoint } from './asBase'
import { refreshAccessToken } from './refresh'
import { isTokenExpired, readAccessToken, tokensFromResponse, type BackendTokenFields } from './tokens'
import type { AuthTokens, AuthUser } from './types'

export {
  tokensFromResponse,
  readAccessToken,
  readTokenSubject,
  isTokenExpired,
  decodeBase64UrlJson,
  onSessionChange,
  type BackendTokenFields,
} from './tokens'
// Unverified claim reads, shared with `@adh-sdk/auth/server` from a directive-free module.
export { jwtClaims, tokenSubject, tokenTenantId, tokenExpiresAtMs, type JwtClaims } from './jwt-claims'
// The one refresh `authedFetch` runs after a 401 (single-flight, safe against a racing login or
// logout), for a caller that holds a token outside a fetch: the SSE transport, whose EventSource
// never sees the 401.
export { refreshAccessToken } from './refresh'
// The same subject as a hook — provider-agnostic sign-in for shared components.
export { useTokenSubject } from './use-token-subject'

export { apiBase, apiUrl, configureApiBase, toolkitPath } from './api-base'

export {
  listAllV1,
  listAllPublicV1,
  listV1Page,
  publicJson,
  withSiteToken,
  siteTokenFromEnv,
  SITE_TOKEN_HEADER,
  withV1Query,
  unixToIso,
  isoToUnix,
  V1_PAGE_MAX,
  type V1List,
  type V1Deleted,
  type ListAllV1Options,
} from './v1'

// The sign-in settings a sign-in page reads (which buttons show; signups and invitations).
export {
  readSignInSettings,
  signInSettingsUrl,
  useSignInSettings,
  signupsOpen,
  invitationsOpen,
  providerAllowed,
  SignInSettingsStatus,
  SignInSettingsShapeError,
  type SignInSettings,
  type SignInSettingsState,
  type SignInSettingsTarget,
  type SignInLocation,
} from './sign-in-settings'

// Injected by the host so its telemetry fetch-wrapper can tag the physical
// RequestInit this client retries after a refresh (or the exchange retry after a
// network drop). The marker and its consumer must share one identity-keyed
// WeakSet, so the host's function is injected rather than reimplemented here —
// the same registered-hook pattern as report.ts's setAuthErrorReporter. No-op
// until a host wires it; untagged telemetry is the only cost.
let retryMarker: ((init: object) => void) | null = null

/** Wire the host's retried-request marker (e.g. @adh-sdk/adh's
 *  `markRetriedRequest`). Pass null to unregister. */
export function setAuthRetryMarker(fn: ((init: object) => void) | null): void {
  retryMarker = fn
}

function markRetriedRequest(init: object): void {
  retryMarker?.(init)
}

/** Default same-origin exchange endpoint (the BFF proxy → backend). */
export const DEFAULT_EXCHANGE_PATH = '/api/oauth/signin/exchange'

/** Pause before the single network-failure retry in {@link exchangeSsoCode} —
 *  long enough for a dropped connection to re-establish, short enough that the
 *  callback page doesn't feel hung (and well inside the exchange code's TTL). */
const EXCHANGE_NETWORK_RETRY_DELAY_MS = 750

/** Thrown by authedFetch on a non-ok HTTP response, carrying the status so
 *  callers can tell a dead session (401, after the one refresh+retry) from a
 *  transient backend failure (5xx) and react differently — e.g. the bootstrap
 *  revalidation keeps a session on a 5xx but drops it on a 401. Extends Error,
 *  so existing `catch`/`.message` consumers are unaffected. */
export class AuthHttpError extends Error {
  constructor(
    readonly status: number,
    message: string,
    /** Machine-readable error code from the backend body (`error.code` or
     *  top-level `code`), when present — so callers can branch on a stable code
     *  instead of matching the human message. */
    readonly code?: string,
    /** The full parsed JSON body, when the response had one — the message and code
     *  above are extracted from it, but a caller may need a structured field
     *  neither covers (e.g. `{ error: { neededBy: [...] } }`). The body is already
     *  consumed building this error, so this is the only way to reach it; a caller
     *  reads it defensively (`unknown`), since the shape is endpoint-specific. */
    readonly body?: unknown,
  ) {
    super(message)
    this.name = 'AuthHttpError'
  }
}

/**
 * Trade a one-time SSO exchange `code` (handed back by the authorization server
 * in the callback fragment) for a session. The single place both the dedicated
 * {@link AuthCallback} page and the in-place AuthProvider handler exchange a
 * code, so the request shape lives once. Throws {@link AuthHttpError} (carrying the
 * status + machine code) on failure, so callers can tell an expected 4xx (a stale /
 * invalid code) from a 5xx backend failure worth reporting.
 */
export async function exchangeSsoCode(
  code: string,
  exchangePath: string = DEFAULT_EXCHANGE_PATH,
): Promise<{ tokens: AuthTokens; user: AuthUser }> {
  const attempt = (retried: boolean): Promise<Response> => {
    const init: RequestInit = {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ code }),
    }
    if (retried) markRetriedRequest(init)
    return fetch(exchangePath, init)
  }
  let res: Response
  try {
    res = await attempt(false)
  } catch {
    // Network-level failure: fetch rejected, so no HTTP response ever arrived and
    // the one-time code was NOT consumed by a request that reached the backend —
    // a single short-pause retry can still redeem it. If the first request DID
    // reach the backend and only its response was lost, the retry 401s
    // ("invalid or expired exchange code"), which is the same dead end the user
    // hit without a retry — so this can only improve the outcome, never mint a
    // second session. An HTTP error (the `!res.ok` below) is never retried: the
    // code is spent and a re-POST cannot help.
    await new Promise((r) => setTimeout(r, EXCHANGE_NETWORK_RETRY_DELAY_MS))
    res = await attempt(true)
  }
  if (!res.ok) {
    throw await responseError(res, 'Sign-in failed')
  }
  const data = (await res.json()) as BackendTokenFields & { user: AuthUser }
  return { tokens: tokensFromResponse(data), user: data.user }
}

export function extractErrorMessage(body: unknown, fallback: string): string {
  if (body && typeof body === 'object') {
    const obj = body as {
      error?: unknown
      message?: unknown
      title?: unknown
      detail?: unknown
      status?: unknown
    }
    if (typeof obj.error === 'string') return obj.error
    // Nested { error: { message } } (the backend's structured error shape).
    if (obj.error && typeof obj.error === 'object') {
      const nested = obj.error as { message?: unknown }
      if (typeof nested.message === 'string') return nested.message
    }
    if (typeof obj.message === 'string') return obj.message
    // RFC 9457 problem+json, which the backend's integration routers emit:
    // `{ type, title, status, detail, instance }`. `detail` is the sentence about THIS
    // occurrence — "no GitHub App is configured", "the private key could not be read" —
    // while `title` is only the status reason phrase. Reading `title` first turned every
    // failure on that whole surface into the words "Bad Request", with the one line that
    // said what to do about it parsed and then dropped. `detail` therefore wins, and it is
    // recognized by the pair that identifies the document rather than by `detail` alone,
    // so a legacy body that happens to carry a `detail` field keeps its old reading.
    if (typeof obj.detail === 'string' && typeof obj.title === 'string' && typeof obj.status === 'number') {
      return obj.detail
    }
    if (typeof obj.title === 'string') return obj.title
  }
  return fallback
}

/** Pull a machine error code from `{ error: { code } }` or a top-level `code`. */
export function extractErrorCode(body: unknown): string | undefined {
  if (body && typeof body === 'object') {
    const obj = body as { error?: unknown; code?: unknown }
    if (obj.error && typeof obj.error === 'object') {
      const nested = obj.error as { code?: unknown }
      if (typeof nested.code === 'string') return nested.code
    }
    if (typeof obj.code === 'string') return obj.code
  }
  return undefined
}

export async function readErrorMessage(res: Response, fallback: string): Promise<string> {
  const body = await res.json().catch(() => null)
  return extractErrorMessage(body, fallback)
}

/** The {@link AuthHttpError} for a non-ok response, its body read once for the
 *  message, code and body. `throw await responseError(res, '…')` keeps the status
 *  on the error, which is what lets reportUnexpectedAuthError drop an expected 4xx
 *  (a plain `new Error(message)` has none, so every 4xx used to be reported).
 *  `fallback` words a 4xx, the user's side; a 5xx with no message in its body is
 *  `Server error (<status>)`, so a backend failure never reads as a user mistake. */
export async function responseError(res: Response, fallback: string): Promise<AuthHttpError> {
  const body = await res.json().catch(() => null)
  const message = extractErrorMessage(body, res.status >= 500 ? `Server error (${res.status})` : fallback)
  return new AuthHttpError(res.status, message, extractErrorCode(body), body)
}

/** Where a Bearer request is sent: `apiUrl` for a data call (it follows the configured API
 *  base), the identity for an authorization-server call (`asEndpoint` already chose its host). */
type ResolveUrl = (url: string) => string

const asIs: ResolveUrl = (url) => url

async function rawFetch(
  url: string,
  init: RequestInit,
  token: string | null,
  resolve: ResolveUrl,
  retried = false,
): Promise<Response> {
  const headers: Record<string, string> = {
    ...((init.headers as Record<string, string>) ?? {}),
  }
  if (init.body != null && !('Content-Type' in headers)) {
    headers['Content-Type'] = 'application/json'
  }
  if (token) headers['Authorization'] = `Bearer ${token}`
  // Build the final init here, so mark the *exact* object handed to fetch (the spread
  // makes a fresh object) — lets the telemetry fetch wrapper tag this physical request
  // as the post-refresh retry that paid the auth waterfall.
  const finalInit: RequestInit = { ...init, headers }
  if (retried) markRetriedRequest(finalInit)
  // A data call's `/api/...` goes to the configured API base (api-base.ts): unchanged by
  // default, the backend's own origin on a host with no `/api` rewrite.
  return fetch(resolve(url), finalInit)
}

/**
 * The Bearer-authed fetch the JSON helpers are built on, exposed for callers
 * that need the raw {@link Response} rather than a parsed body — e.g. consuming
 * a streaming `text/event-stream` body via `res.body.getReader()`. Carries the
 * same one-refresh-then-retry-on-401 waterfall, so a long-lived stream survives
 * an access-token expiry on (re)connect. Throws {@link AuthHttpError} on a
 * non-ok response (its body is read once to build the message), so a 200 SSE
 * response is returned with its body untouched and ready to stream.
 *
 * `init` defaults to `{}`, matching {@link authedJson} and {@link authedRequest} below: a
 * caller that wants a bare GET with no extra headers/body should not have to write `{}` at
 * every call site. This also makes the function assignable where a *lesser*-required
 * `(path: string, init?: RequestInit) => Promise<Response>` fetcher type is expected — e.g.
 * `@adh-sdk/registry`'s `Fetcher` — without a call-site adapter: widening a required
 * parameter to optional is TypeScript-safe everywhere this was already being called with a
 * defined `init`, and unlocks the sites that were not.
 */
export async function authedFetch(url: string, init: RequestInit = {}): Promise<Response> {
  return bearerFetch(url, init, apiUrl)
}

/** {@link authedFetch} with the destination rule passed in: the one 401 waterfall both data
 *  calls and authorization-server calls share. */
async function bearerFetch(url: string, init: RequestInit, resolve: ResolveUrl): Promise<Response> {
  let res = await rawFetch(url, init, readAccessToken(), resolve)

  if (res.status === 401) {
    // One refresh + one retry only. If the retried request also 401s, the
    // session is unrecoverable (the refresh token was rejected too) — fall
    // through to the !res.ok throw below rather than looping on refresh.
    const refreshed = await refreshAccessToken()
    if (refreshed) res = await rawFetch(url, init, refreshed, resolve, true)
  }

  if (!res.ok) {
    throw await responseError(res, `HTTP ${res.status}`)
  }
  return res
}

/** What {@link authedUpload} sends with the body. */
export interface AuthedUploadOptions {
  /** The request's Content-Type: the uploaded file's type. */
  contentType: string
  /** Follows the upload: `(loaded, total)`. */
  onProgress?: (loaded: number, total: number) => void
  /** Aborts the request; the promise then rejects with an `AbortError` DOMException. */
  signal?: AbortSignal
}

/** The statuses whose Response carries no body (the Response constructor refuses one). */
const NULL_BODY_STATUSES = new Set([204, 205, 304])

/** How close to its `exp` a stored access token is refreshed before an upload starts: an upload
 *  runs for seconds to minutes, and a token that lapses before the server reads the request costs
 *  the whole body a second time. */
const UPLOAD_REFRESH_MARGIN_MS = 60_000

/** One XHR PUT of `body` with the bearer, answered as a {@link Response}. Rejects with a
 *  `TypeError` when the network drops (as `fetch` does, so no status reads as a lost request) and
 *  with an `AbortError` DOMException when `signal` aborts. `retried` marks the request as the
 *  post-refresh retry, as `rawFetch` marks its RequestInit. */
function xhrPut(
  url: string,
  body: Blob,
  opts: AuthedUploadOptions,
  token: string | null,
  retried = false,
): Promise<Response> {
  const { contentType, onProgress, signal } = opts
  return new Promise<Response>((resolve, reject) => {
    const aborted = () => new DOMException('The upload was aborted', 'AbortError')
    if (signal?.aborted) {
      reject(aborted())
      return
    }
    const xhr = new XMLHttpRequest()
    const onAbortSignal = () => xhr.abort()
    const settle = () => signal?.removeEventListener('abort', onAbortSignal)

    // The request as a RequestInit, so the retry is marked the way every other authed helper
    // marks it; the XHR is configured from this one object.
    const headers: Record<string, string> = { 'Content-Type': contentType }
    if (token) headers['Authorization'] = `Bearer ${token}`
    const init: RequestInit = { method: 'PUT', headers, body }
    if (retried) markRetriedRequest(init)

    xhr.open('PUT', url)
    xhr.responseType = 'text'
    for (const [name, value] of Object.entries(headers)) xhr.setRequestHeader(name, value)
    if (onProgress) {
      xhr.upload.onprogress = (e: ProgressEvent) => {
        onProgress(e.loaded, e.lengthComputable ? e.total : body.size)
      }
    }
    xhr.onload = () => {
      settle()
      const status = xhr.status
      // The Response constructor throws a RangeError for a status outside 200–599 (0 included),
      // and a throw in this handler would leave the promise pending forever. Such a status is no
      // HTTP answer this client can read, so it rejects as a lost request does.
      if (!(status >= 200 && status <= 599)) {
        reject(new TypeError(`The upload failed: the server answered with no usable status (${status})`))
        return
      }
      try {
        const type = xhr.getResponseHeader('Content-Type')
        resolve(
          new Response(NULL_BODY_STATUSES.has(status) ? null : (xhr.responseText ?? ''), {
            status,
            headers: type ? { 'Content-Type': type } : {},
          }),
        )
      } catch (err) {
        reject(err)
      }
    }
    xhr.onerror = () => {
      settle()
      reject(new TypeError('The upload failed: the server could not be reached'))
    }
    xhr.onabort = () => {
      settle()
      reject(aborted())
    }
    signal?.addEventListener('abort', onAbortSignal, { once: true })
    xhr.send(body)
  })
}

/**
 * PUT a file's bytes to a data route with the bearer and upload progress: {@link authedFetch}'s
 * contract for a body `fetch` cannot follow. It goes through `XMLHttpRequest`, because only XHR
 * reports upload progress, and because XHR sets `Content-Length` from the Blob where a streamed
 * `fetch` body is chunked (a route that needs the length answers 411 to that).
 *
 * The path goes through `apiUrl`, as every data call's does. A stored token that has expired, or
 * expires within {@link UPLOAD_REFRESH_MARGIN_MS}, is refreshed before the body is sent, so an
 * expired session does not send the whole file twice. Otherwise a 401 runs the one refresh and the
 * one retry `authedFetch` runs, the retry marked as `rawFetch` marks it. A refresh made before the
 * send is that one refresh: a 401 after it is a dead session and is not retried. A non-ok answer
 * throws {@link AuthHttpError} through `responseError`, so a caller reads the status and the
 * backend's code as it does for any other call. Answers the ok {@link Response}, its body unread.
 */
export async function authedUpload(
  path: string,
  body: Blob,
  opts: AuthedUploadOptions,
): Promise<Response> {
  const url = apiUrl(path)
  let token = readAccessToken()
  const refreshFirst = isTokenExpired(token, Date.now() + UPLOAD_REFRESH_MARGIN_MS)
  // A failed refresh keeps the stored token: the server's 401 then says the session is dead.
  if (refreshFirst) token = (await refreshAccessToken()) ?? token
  let res = await xhrPut(url, body, opts, token)
  if (res.status === 401 && !refreshFirst) {
    // One refresh + one retry, as bearerFetch: a second 401 is a dead session.
    const refreshed = await refreshAccessToken()
    if (refreshed) res = await xhrPut(url, body, opts, refreshed, true)
  }
  if (!res.ok) {
    throw await responseError(res, `HTTP ${res.status}`)
  }
  return res
}

export async function authedJson<T>(url: string, init: RequestInit = {}): Promise<T> {
  const res = await authedFetch(url, init)
  if (res.status === 204) throw new Error('Unexpected empty response (204 No Content); use authedRequest for endpoints with no body')
  return (await res.json()) as T
}

export async function authedRequest(url: string, init: RequestInit = {}): Promise<void> {
  await authedFetch(url, init)
}

export interface LinkProviderInput {
  clientSlug: string
  providerSlug: string
  code: string
  redirectUri: string
}

/** Attach an OAuth identity (obtained via the link-mode redirect) to the
 *  authenticated user. POSTs to the JWT-gated POST /v1/account/login_methods (`type: provider`); resolves on
 *  success, throws AuthHttpError (carrying the backend message) on conflict.
 *
 *  It goes to the AUTHORIZATION SERVER, not to this site's `/api` proxy, and that is
 *  not interchangeable: the `code` being redeemed was minted for the AS, against the
 *  provider redirect_uri the AS registered, and the account rows it links live in the
 *  AS's database. `.shipr` points `auth_url` and `backend_url` at the same host in
 *  every deployed tier today — which is exactly why a hard-coded `/api/…` looked
 *  correct — but it declares them separately, and the local dev suite ALREADY splits
 *  them: the site's proxy reaches this worktree's own backend while the AS is the
 *  shared auth service. Sent there, the link is written into the wrong database.
 *  `asEndpoint` keeps the same-origin `/api/v1/account/login_methods` shape when no AS base
 *  is configured, so an unconfigured build behaves exactly as before. That fallback is sent
 *  as it is, never through `apiUrl`: a configured API base names the data backend, and
 *  rewriting the fallback onto it would send the link to the data backend after all. */
export async function linkProvider(
  input: LinkProviderInput,
  /** AS base; defaults to `NEXT_PUBLIC_AUTH_API_URL`. Separate from the wire body,
   *  which is sent verbatim — a base in `input` would be POSTed to the server. */
  opts: { authApiBase?: string } = {},
): Promise<void> {
  await bearerFetch(asEndpoint('/v1/account/login_methods', opts.authApiBase), {
    method: 'POST',
    body: JSON.stringify({
      type: 'provider',
      client_slug: input.clientSlug,
      provider_slug: input.providerSlug,
      code: input.code,
      redirect_uri: input.redirectUri,
    }),
  }, asIs)
}
