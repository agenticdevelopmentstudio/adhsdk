import { describe, it, expect } from 'vitest';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Hono, type Context } from 'hono';
import { MAX_AGE_SECONDS, SESSION_COOKIE, resetSessionCookie, sessionCookieMaxAge, setSessionCookie } from '../src/auth/cookie';

// The session cookie's one writer and its Max-Age (cookbook status/service/auth:
// session-cookie-max-age, session-cookie-max-age-remaining; middleware:
// require-auth-resets-session-cookie; routes: auth-me-renews-session). Test names
// carry the sign-in-sticks phase 2 case ids.

const SECOND = 1000;
const DAY = 24 * 60 * 60 * SECOND;
const SRC = join(dirname(fileURLToPath(import.meta.url)), '..', 'src');

function source(rel: string): string {
  return readFileSync(join(SRC, rel), 'utf8');
}

function allSources(dir: string = SRC): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return allSources(path);
    return path.endsWith('.ts') ? [path] : [];
  });
}

/** The Set-Cookie a one-route Hono app answers when the route calls `write`. */
async function cookieFrom(write: (c: Context) => Response): Promise<string> {
  const app = new Hono();
  app.get('/', write);
  const res = await app.request('/');
  const [c] = res.headers.getSetCookie();
  if (!c) throw new Error('no Set-Cookie');
  return c;
}

describe('sessionCookieMaxAge', () => {
  const now = Date.UTC(2026, 11, 27, 12, 0, 0);

  it('status-server-auth-046: 30 days left is 2592000 and 20 days left is 1728000', () => {
    expect(sessionCookieMaxAge(new Date(now + 30 * DAY), now)).toBe(2_592_000);
    expect(sessionCookieMaxAge(new Date(now + 20 * DAY), now)).toBe(1_728_000);
  });

  it('rounds a part second up, so a just-renewed session a few ms later is still 2592000', () => {
    expect(sessionCookieMaxAge(new Date(now + 30 * DAY), now + 5)).toBe(2_592_000);
  });

  it('2.3.11: is never zero or negative for a session about to expire, or one already past', () => {
    expect(sessionCookieMaxAge(new Date(now + 500), now)).toBe(1);
    expect(sessionCookieMaxAge(new Date(now), now)).toBe(1);
    expect(sessionCookieMaxAge(new Date(now - SECOND), now)).toBe(1);
  });
});

describe('setSessionCookie', () => {
  it('2.3.10: with no Max-Age (sign-in) it sets the full 30 days, the session lifetime', async () => {
    expect(MAX_AGE_SECONDS).toBe(2_592_000);
    const c = await cookieFrom((ctx) => {
      setSessionCookie(ctx, 'tok', { cookieSecure: true });
      return ctx.text('ok');
    });
    expect(c.startsWith(`${SESSION_COOKIE}=tok;`)).toBe(true);
    expect(c).toMatch(/;\s*Max-Age=2592000(;|$)/);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(c).toMatch(/;\s*Path=\/(;|$)/);
    expect(c).toMatch(/;\s*Secure(;|$)/);
  });

  it('2.3.10: a given Max-Age (a session use) is the one set, the other attributes the same', async () => {
    const c = await cookieFrom((ctx) => {
      setSessionCookie(ctx, 'tok', { cookieSecure: false }, 1_728_000);
      return ctx.text('ok');
    });
    expect(c).toMatch(/;\s*Max-Age=1728000(;|$)/);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(c).toMatch(/;\s*Path=\/(;|$)/);
    expect(c).not.toMatch(/;\s*Secure(;|$)/);
  });
});

describe('the cookie is re-set through setSessionCookie, its attributes written once', () => {
  it('2.3.8: src/middleware/auth.ts re-sets the cookie through resetSessionCookie', () => {
    const mw = source('middleware/auth.ts');
    expect(mw).toMatch(/import \{[^}]*\bresetSessionCookie\b[^}]*\} from '\.\.\/auth\/cookie'/);
    expect(mw).toMatch(/resetSessionCookie\(c, resolved\.session, config\)/);
  });

  it('2.5.8: GET /auth/me re-sets the cookie through resetSessionCookie', () => {
    const routes = source('routes/auth.ts');
    expect(routes).toMatch(/resetSessionCookie\(c, session\.signedIn, config\)/);
  });

  it('resetSessionCookie re-sets the same token with the remaining lifetime, through setSessionCookie', async () => {
    const cookie = source('auth/cookie.ts');
    expect(cookie).toMatch(/setSessionCookie\(c, use\.token, config, sessionCookieMaxAge\(use\.expiresAt\)\)/);
    const c = await cookieFrom((ctx) => {
      resetSessionCookie(ctx, { token: 'tok', expiresAt: new Date(Date.now() + 20 * 86_400_000) }, { cookieSecure: true });
      return ctx.text('ok');
    });
    expect(c.startsWith(`${SESSION_COOKIE}=tok;`)).toBe(true);
    const maxAge = Number(/Max-Age=(\d+)/.exec(c)?.[1]);
    expect(Math.abs(maxAge - 1_728_000)).toBeLessThanOrEqual(60);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*Secure(;|$)/);
  });

  it("2.3.9 / 2.5.8: the cookie's attributes (HttpOnly, SameSite, Path, Max-Age, Secure) are written only in src/auth/cookie.ts", () => {
    for (const rel of ['middleware/auth.ts', 'routes/auth.ts', 'auth/default-adapter.ts', 'auth/session.ts']) {
      const text = source(rel);
      expect(text, rel).not.toMatch(/\bhttpOnly\s*:/);
      expect(text, rel).not.toMatch(/\bsameSite\s*:/);
      expect(text, rel).not.toMatch(/\bmaxAge\s*:/);
      expect(text, rel).not.toMatch(/\bsecure\s*:/);
    }
    // No file but cookie.ts calls hono's setCookie for the session cookie.
    const writers = allSources()
      .filter((path) => /setCookie\([^)]*(SESSION_COOKIE|'status_auth')/.test(readFileSync(path, 'utf8')))
      .map((path) => relative(SRC, path));
    expect(writers).toEqual([join('auth', 'cookie.ts')]);
  });
});
