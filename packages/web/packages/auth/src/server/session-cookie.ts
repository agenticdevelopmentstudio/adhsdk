// The hub's session cookie: a copy of the access token, kept on the hub's own origin so the
// hub's SERVER can render a signed-in workspace page in its first HTML.
//
// It is NEVER a credential to the backend. The backend reads `Authorization: Bearer` only, and
// must never accept this cookie (that would make every cross-site form post authenticated). The
// hub's server reads it here and turns it back into a Bearer header for one read-only fetch, and
// the backend verifies the token there, signature and `token_version` both. Nothing in this file
// verifies a signature: a forged value earns its sender a 401 from the backend, nothing more.
//
// The browser half is `configureSessionCookieSync` (`../session-cookie-sync.ts`), which POSTs the
// token to the hub's `/api/hub-session` route on every session change; the route uses
// `hubSessionCookie` below to build the Set-Cookie. Design:
// fishlampplanning `docs/planning/2026-12-02-workspace-load-perf-phase-7-design.md`, section 3.
//
// Server-safe: no directive, and it imports only the directive-free claim reads.

import { tokenExpiresAtMs, tokenSubject, tokenTenantId } from '../jwt-claims'

/** The cookie's name on HTTPS. The `__Host-` prefix makes a browser refuse it unless it is
 *  Secure, `Path=/` and has no `Domain`, so a sibling subdomain (where product sites live)
 *  cannot plant one. */
export const HUB_SESSION_COOKIE_SECURE = '__Host-adh_hub_at'

/** The cookie's name on a plain-HTTP local hub, where the `__Host-` prefix is impossible. A
 *  server reads it only when told it is local (`allowInsecureName`). */
export const HUB_SESSION_COOKIE_LOCAL = 'adh_hub_at'

/** Seconds taken off the token's remaining life, so the cookie is gone before its token is. */
export const HUB_SESSION_COOKIE_SKEW_S = 30

/** The attributes every Set-Cookie for this cookie carries, besides `secure` and `maxAge`.
 *  `Path=/` is forced by the `__Host-` prefix, and by workspace slugs having no fixed prefix. */
export const HUB_SESSION_COOKIE_ATTRS = { httpOnly: true, sameSite: 'lax', path: '/' } as const

/**
 * The response header the session route MUST put on every success (2xx) answer to a POST, naming
 * what it did with the cookie:
 *
 * - `set`: it set the cookie to the Bearer token it was sent.
 * - `cleared`: it set no cookie for that token (fewer than {@link HUB_SESSION_COOKIE_SKEW_S}
 *   seconds of life were left, so `hubSessionCookie` answered null) and cleared any it had.
 *
 * The browser sync records a token as synced only on `set`. A 2xx POST without this header, or
 * with any other value, is a route that does not meet the contract: the sync reports it and
 * records nothing, so the next change sends the token again. A DELETE needs only a 2xx.
 */
export const HUB_SESSION_OUTCOME_HEADER = 'X-Hub-Session'

/** The values {@link HUB_SESSION_OUTCOME_HEADER} may carry. */
export type HubSessionOutcome = 'set' | 'cleared'

/** The cookie's name for a response served over HTTPS (`secure`) or plain HTTP. */
export function hubSessionCookieName(secure: boolean): string {
  return secure ? HUB_SESSION_COOKIE_SECURE : HUB_SESSION_COOKIE_LOCAL
}

/** What a route sets: the name, the value (the token itself) and Max-Age in seconds. */
export interface HubSessionCookie {
  name: string
  value: string
  maxAge: number
}

/**
 * The cookie to set for `token`, or null when it must not be set: the token has no readable
 * `exp`, or fewer than {@link HUB_SESSION_COOKIE_SKEW_S} seconds of life are left. Max-Age is
 * `floor((exp − now) / 1000) − 30`, so the token decides how long its copy lives.
 */
export function hubSessionCookie(
  token: string,
  options: { secure: boolean; now: number },
): HubSessionCookie | null {
  const expiresAt = tokenExpiresAtMs(token)
  if (expiresAt === null) return null
  const maxAge = Math.floor((expiresAt - options.now) / 1000) - HUB_SESSION_COOKIE_SKEW_S
  if (maxAge <= 0) return null
  return { name: hubSessionCookieName(options.secure), value: token, maxAge }
}

/** The one thing a reader needs from a cookie jar. Next's `cookies()` and its
 *  `RequestCookies` both fit. */
export interface CookieJarLike {
  get(name: string): { value: string } | undefined
}

/** A readable, unexpired session cookie. `token` is for the server's own Bearer fetch and must
 *  never be passed to the client: the rest may. */
export interface HubSession {
  token: string
  subject: string | null
  tenantId: string | null
  /** The token's expiry in milliseconds since the epoch. */
  exp: number
}

/**
 * Read the session cookie from `jar`. It reads the secure name, and the plain local name only
 * when `allowInsecureName` (a local hub over HTTP). Returns null for a missing cookie, a value
 * that is not a JWT with a numeric `exp`, or a token that has expired at `now` (ms) — so a
 * cookie that outlived its token, through clock skew or a failed delete, is never replayed.
 */
export function readHubSessionCookie(
  jar: CookieJarLike,
  now: number,
  options: { allowInsecureName?: boolean } = {},
): HubSession | null {
  const raw =
    jar.get(HUB_SESSION_COOKIE_SECURE)?.value ||
    (options.allowInsecureName ? jar.get(HUB_SESSION_COOKIE_LOCAL)?.value : undefined)
  if (!raw) return null
  const exp = tokenExpiresAtMs(raw)
  if (exp === null || exp <= now) return null
  return { token: raw, subject: tokenSubject(raw), tenantId: tokenTenantId(raw), exp }
}
