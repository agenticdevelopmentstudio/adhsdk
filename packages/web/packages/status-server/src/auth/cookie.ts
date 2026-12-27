import { setCookie, deleteCookie, getCookie } from 'hono/cookie';
import type { Context } from 'hono';
import type { StatusConfig } from '../config/port';
import { SESSION_TTL_MS } from '../storage/ports';
import type { SessionUse } from './port';

export const SESSION_COOKIE = 'status_auth';
export const MAX_AGE_SECONDS = SESSION_TTL_MS / 1000; // 30 days, the session's lifetime

/** The cookie Max-Age for a session expiring at `expiresAt`: its remaining server
 *  lifetime in whole seconds, rounded up and never below 1, so the browser's cookie
 *  matches the server's session to within a second. */
export function sessionCookieMaxAge(expiresAt: Date, now: number = Date.now()): number {
  return Math.max(1, Math.ceil((expiresAt.getTime() - now) / 1000));
}

/** Set the opaque session token in the httpOnly `status_auth` cookie. `SameSite=Lax`
 *  so the GitHub OAuth redirect back to /home still carries it; `Secure` in prod
 *  (https), opt-out via COOKIE_INSECURE=1 for http local dev / e2e. The one writer of
 *  the cookie's attributes: sign-in (the full 30 days, the default) and every
 *  signed-in session use (its remaining lifetime, `sessionCookieMaxAge`) call it. */
export function setSessionCookie(
  c: Context,
  token: string,
  config: Pick<StatusConfig, 'cookieSecure'>,
  maxAgeSeconds: number = MAX_AGE_SECONDS,
): void {
  setCookie(c, SESSION_COOKIE, token, {
    httpOnly: true,
    secure: config.cookieSecure,
    sameSite: 'Lax',
    path: '/',
    maxAge: maxAgeSeconds,
  });
}

/** Re-set the cookie for a signed-in session use, renewed or not: the same token,
 *  Max-Age exactly `MAX_AGE_SECONDS` on the use that renewed the session, otherwise
 *  its remaining server lifetime. A renewal's Max-Age is never recomputed from the
 *  stored expiry: the store keeps whole seconds and the clock moves on after its
 *  write, so that would sometimes give 2591999. Either way the cookie matches the
 *  server's session to within a second. The one re-set of a session use's cookie and
 *  the one home of this rule: `requireAuth` and `GET /auth/me` both call it. */
export function resetSessionCookie(
  c: Context,
  use: SessionUse,
  config: Pick<StatusConfig, 'cookieSecure'>,
): void {
  const maxAge = use.renewed ? MAX_AGE_SECONDS : sessionCookieMaxAge(use.expiresAt);
  setSessionCookie(c, use.token, config, maxAge);
}

/** A `Cache-Control` directive's name, lowercased: `max-age=60` → `max-age`. */
function directiveName(directive: string): string {
  return directive.split('=', 1)[0].trim().toLowerCase();
}

/** True when `directive` already keeps the whole response out of a shared cache:
 *  `no-store`, or an unqualified `private`. A field-qualified `private="X-Foo"`
 *  keeps only the listed fields private (RFC 9111 §5.2.2.7), so it does not count. */
function isWholeResponsePrivate(directive: string): boolean {
  const d = directive.trim().toLowerCase();
  return d === 'private' || directiveName(d) === 'no-store';
}

/** The `Cache-Control` for a response that carries the re-set session cookie: never
 *  storable by a shared cache, which could replay one user's session token to
 *  others. A value that already holds an unqualified `private` or a `no-store`
 *  directive (case-insensitively, as a whole directive) stands; a field-qualified
 *  `private="..."` does not count and is kept, with `private` appended. Any other value has every `public`
 *  directive removed and `private` appended, its other directives kept in order:
 *  `max-age=60` → `max-age=60, private`, `public, max-age=60` → `max-age=60, private`,
 *  `no-cache, no-transform` → `no-cache, no-transform, private`; no value becomes
 *  `private`. The one home of this rule: `requireAuth`, `GET /auth/me` and `/mcp`
 *  apply it. */
export function privateCacheControl(value: string | null | undefined): string {
  const directives = (value ?? '').split(',').map((d) => d.trim()).filter((d) => d.length > 0);
  if (directives.some(isWholeResponsePrivate)) return value as string;
  return [...directives.filter((d) => directiveName(d) !== 'public'), 'private'].join(', ');
}

/** Rewrite `res`'s `Cache-Control` through `privateCacheControl`, in place. */
export function makeResponsePrivate(res: Response): void {
  res.headers.set('Cache-Control', privateCacheControl(res.headers.get('Cache-Control')));
}

export function clearSessionCookie(c: Context): void {
  deleteCookie(c, SESSION_COOKIE, { path: '/' });
}

export function readSessionCookie(c: Context): string | undefined {
  return getCookie(c, SESSION_COOKIE);
}
