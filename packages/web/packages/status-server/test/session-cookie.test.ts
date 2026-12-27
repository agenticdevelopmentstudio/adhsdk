import { describe, it, expect, vi, afterEach } from 'vitest';
import { Hono, type Context } from 'hono';
import { MAX_AGE_SECONDS, SESSION_COOKIE, privateCacheControl, resetSessionCookie, sessionCookieMaxAge, setSessionCookie } from '../src/auth/cookie';
import { SESSION_TTL_MS } from '../src/storage/ports';

// The session cookie's one writer and its Max-Age (cookbook status/service/auth:
// session-cookie-max-age, session-cookie-max-age-remaining, session-cookie-reset-on-use; middleware:
// require-auth-resets-session-cookie; routes: auth-me-renews-session). The re-set on a
// signed-in use (requireAuth, GET /auth/me) is asserted on responses in
// session-renewal.int.test.ts. Test names carry the sign-in-sticks phase 2 case ids.

const SECOND = 1000;
const DAY = 24 * 60 * 60 * SECOND;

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

  it('rounds a part second up', () => {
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

describe('resetSessionCookie', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  /** The Max-Age of a Set-Cookie header, in seconds. */
  function maxAgeOf(c: string): number {
    return Number(/;\s*Max-Age=(\d+)(;|$)/.exec(c)?.[1]);
  }

  it('status-server-auth-048: a renewing use is exactly 2592000 even when the stored second is more than a second behind the clock', async () => {
    // A renewal at 12:00:00.900 stores expires_at as the whole second below
    // renewal time + 30 days (the column keeps seconds); the cookie is set at
    // 12:00:01.200, so the remaining lifetime is 30 days less 1.2 s.
    const renewedAt = Date.UTC(2026, 11, 27, 12, 0, 0, 900);
    const stored = new Date(Math.floor((renewedAt + SESSION_TTL_MS) / 1000) * 1000);
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(renewedAt + 300);
    const renewed = await cookieFrom((ctx) => {
      resetSessionCookie(ctx, { token: 'tok', expiresAt: stored, renewed: true }, { cookieSecure: true });
      return ctx.text('ok');
    });
    expect(maxAgeOf(renewed)).toBe(2_592_000);
    // The same use not marked renewed gets its remaining lifetime: one second short,
    // what the renewal used to send.
    const remaining = await cookieFrom((ctx) => {
      resetSessionCookie(ctx, { token: 'tok', expiresAt: stored }, { cookieSecure: true });
      return ctx.text('ok');
    });
    expect(maxAgeOf(remaining)).toBe(2_591_999);
  });

  it('re-sets the same token with Max-Age equal to the remaining lifetime, the sign-in attributes kept', async () => {
    const c = await cookieFrom((ctx) => {
      resetSessionCookie(ctx, { token: 'tok', expiresAt: new Date(Date.now() + 20 * DAY) }, { cookieSecure: true });
      return ctx.text('ok');
    });
    expect(c.startsWith(`${SESSION_COOKIE}=tok;`)).toBe(true);
    expect(Math.abs(Number(/Max-Age=(\d+)/.exec(c)?.[1]) - 1_728_000)).toBeLessThanOrEqual(60);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(c).toMatch(/;\s*Path=\/(;|$)/);
    expect(c).toMatch(/;\s*Secure(;|$)/);
  });

  it('follows config.cookieSecure false: no Secure, the other attributes the same', async () => {
    const c = await cookieFrom((ctx) => {
      resetSessionCookie(ctx, { token: 'tok', expiresAt: new Date(Date.now() + 10 * DAY) }, { cookieSecure: false });
      return ctx.text('ok');
    });
    expect(c.startsWith(`${SESSION_COOKIE}=tok;`)).toBe(true);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(c).toMatch(/;\s*Path=\/(;|$)/);
    expect(c).not.toMatch(/;\s*Secure(;|$)/);
  });
});

describe('privateCacheControl', () => {
  it('status-server-middleware-030: private is appended and public dropped unless the value holds private or no-store', () => {
    expect(privateCacheControl('public, max-age=60')).toBe('max-age=60, private');
    expect(privateCacheControl('max-age=60')).toBe('max-age=60, private');
    expect(privateCacheControl('s-maxage=60')).toBe('s-maxage=60, private');
    expect(privateCacheControl('no-cache, no-transform')).toBe('no-cache, no-transform, private');
    expect(privateCacheControl('Max-Age=30, Public')).toBe('Max-Age=30, private');
    expect(privateCacheControl(null)).toBe('private');
    expect(privateCacheControl(undefined)).toBe('private');
    expect(privateCacheControl('')).toBe('private');
    expect(privateCacheControl('no-store')).toBe('no-store');
    expect(privateCacheControl('private, max-age=5')).toBe('private, max-age=5');
    expect(privateCacheControl('PRIVATE')).toBe('PRIVATE');
    expect(privateCacheControl('No-Store, max-age=0')).toBe('No-Store, max-age=0');
    // A directive whose name only contains "private" is not the private directive.
    expect(privateCacheControl('x-private-ish, max-age=5')).toBe('x-private-ish, max-age=5, private');
    // A field-qualified private keeps only the listed fields private (RFC 9111 §5.2.2.7).
    expect(privateCacheControl('private="X-Foo", max-age=5')).toBe('private="X-Foo", max-age=5, private');
  });
});
