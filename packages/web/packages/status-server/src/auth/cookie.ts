import { setCookie, deleteCookie, getCookie } from 'hono/cookie';
import type { Context } from 'hono';
import type { StatusConfig } from '../config/port';
import { SESSION_TTL_MS } from '../storage/ports';

export const SESSION_COOKIE = 'status_auth';
export const MAX_AGE_SECONDS = SESSION_TTL_MS / 1000; // 30 days, the session's lifetime

/** The cookie Max-Age for a session expiring at `expiresAt`: its remaining server
 *  lifetime in whole seconds, rounded up and never below 1 (2592000 right after a
 *  renewal), so the browser's cookie neither outlives nor lags the server's session. */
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

export function clearSessionCookie(c: Context): void {
  deleteCookie(c, SESSION_COOKIE, { path: '/' });
}

export function readSessionCookie(c: Context): string | undefined {
  return getCookie(c, SESSION_COOKIE);
}
