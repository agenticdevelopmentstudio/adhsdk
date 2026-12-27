import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import { createHash } from 'node:crypto';
import { Hono } from 'hono';
import { eq } from 'drizzle-orm';
import { createApp } from '../src/app';
import { createLibsqlStorage } from '../src/libsql';
import { sessions } from '../src/libsql/schema';
import { requireAuth, type AuthVars } from '../src/middleware/auth';
import type { AuthGate } from '../src/auth/port';
import type { UserRole } from '../src/storage/ports';
import { freshDb, type Db } from './helpers/db';
import { testDeps } from './helpers/storage';

// The sliding session (cookbook status/service/auth: session-sliding-renewal,
// session-renewal-throttled, session-renewal-signed-in-only; middleware:
// require-auth-resets-renewed-cookie; routes: auth-me-renews-session).
// Sessions are minted with a chosen lifetime through `createSession(userId, ttlMs)`;
// there is no fake clock.

const DAY = 24 * 60 * 60 * 1000;
const THIRTY_DAYS = 30 * DAY;
const MINUTE = 60 * 1000;

type App = ReturnType<typeof createApp>;

interface Minted {
  token: string;
  userId: string;
}

async function mintSession(db: Db, role: UserRole, ttlMs: number): Promise<Minted> {
  const auth = createLibsqlStorage(db).auth;
  const user = await auth.createUser({
    email: `${role}-${Math.random().toString(36).slice(2)}@test.local`,
    displayName: role,
    role,
  });
  return { token: await auth.createSession(user.id, ttlMs), userId: user.id };
}

function hashOf(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

/** The session row for a token, or undefined when it is gone. */
async function sessionRow(db: Db, token: string) {
  const [row] = await db.select().from(sessions).where(eq(sessions.tokenHash, hashOf(token))).limit(1);
  return row;
}

async function expiresAtMs(db: Db, token: string): Promise<number> {
  const row = await sessionRow(db, token);
  if (!row) throw new Error('session row missing');
  return row.expiresAt.getTime();
}

/** Every `Set-Cookie` header of a response, one entry each. */
function setCookies(res: Response): string[] {
  return res.headers.getSetCookie();
}

/** The `Set-Cookie` headers that name `status_auth`. */
function statusAuthCookies(res: Response): string[] {
  return setCookies(res).filter((c) => c.startsWith('status_auth='));
}

/** The `Set-Cookie` headers that set `status_auth` to a non-empty token. */
function statusAuthTokenCookies(res: Response): string[] {
  return statusAuthCookies(res).filter((c) => /^status_auth=[^;]+/.test(c));
}

function cookie(token: string): { Cookie: string } {
  return { Cookie: `status_auth=${token}` };
}

function expectNear(actualMs: number, expectedMs: number): void {
  expect(Math.abs(actualMs - expectedMs)).toBeLessThan(MINUTE);
}

let app: App;
let db: Db;

beforeEach(async () => {
  delete process.env.AUTH_DISABLED;
  delete process.env.COOKIE_INSECURE;
  process.env.PEER_TOKEN = 'peer-secret';
  db = await freshDb();
  app = createApp(testDeps(db));
});

afterEach(() => {
  delete process.env.AUTH_DISABLED;
  delete process.env.COOKIE_INSECURE;
  delete process.env.PEER_TOKEN;
});

describe('sliding session behind requireAuth', () => {
  it('2.2.1 / 2.3.1-5: an admin session with 10 days left is renewed to 30 days and its cookie re-set', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);

    const set = statusAuthCookies(res);
    expect(set).toHaveLength(1);
    const c = set[0]!;
    expect(c.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(c).toMatch(/;\s*Max-Age=2592000(;|$)/);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(c).toMatch(/;\s*Path=\/(;|$)/);
  });

  it('2.2.2: a viewer session with 10 days left is renewed', async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    expect(statusAuthTokenCookies(res)).toHaveLength(1);
  });

  it('2.2.7: renewal keeps the same token (the row is found by the old token hash; no new row)', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await sessionRow(db, s.token);
    await app.request('/status', { headers: cookie(s.token) });
    const after = await sessionRow(db, s.token);
    expect(after?.id).toBe(before?.id);
    expect(after?.tokenHash).toBe(hashOf(s.token));
    const all = await db.select().from(sessions).where(eq(sessions.userId, s.userId));
    expect(all).toHaveLength(1);
  });

  it('2.2.3 / 2.3.8: a session with 20 days left is left alone and gets no cookie', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.2.4 / 2.3.10: a second request straight after a renewal changes nothing and sets no cookie', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const first = await app.request('/status', { headers: cookie(s.token) });
    expect(statusAuthTokenCookies(first)).toHaveLength(1);
    const renewed = await expiresAtMs(db, s.token);
    const second = await app.request('/status', { headers: cookie(s.token) });
    expect(second.status).toBe(200);
    expect(await expiresAtMs(db, s.token)).toBe(renewed);
    expect(statusAuthCookies(second)).toHaveLength(0);
  });

  it('2.2.5 / 2.3.9: an expired session is refused (401), its row removed, and no token cookie set', async () => {
    const s = await mintSession(db, 'admin', -1000);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(401);
    expect(await sessionRow(db, s.token)).toBeUndefined();
    expect(statusAuthTokenCookies(res)).toHaveLength(0);
  });

  it("2.2.6 / 2.3.11: cookie plus `Authorization: Bearer <same token>` (statussite's BFF) renews as the cookie alone does", async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const res = await app.request('/status', {
      headers: { ...cookie(s.token), Authorization: `Bearer ${s.token}` },
    });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    const set = statusAuthCookies(res);
    expect(set).toHaveLength(1);
    expect(set[0]!.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(set[0]).toMatch(/;\s*Max-Age=2592000(;|$)/);
  });

  it('2.2.8: another route behind requireAuth (/snapshot, /report) renews too', async () => {
    const a = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/snapshot', { headers: cookie(a.token) });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, a.token), Date.now() + THIRTY_DAYS);
    expect(statusAuthTokenCookies(res)).toHaveLength(1);
  });

  it('2.2.9: a public route not behind requireAuth (and not /auth/me) renews nothing', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/health', { headers: cookie(s.token) });
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.2.10: just under 15 days left renews; just over 15 days left does not', async () => {
    const under = await mintSession(db, 'admin', 15 * DAY - 10 * MINUTE);
    const over = await mintSession(db, 'admin', 15 * DAY + 10 * MINUTE);
    const overBefore = await expiresAtMs(db, over.token);

    const r1 = await app.request('/status', { headers: cookie(under.token) });
    expectNear(await expiresAtMs(db, under.token), Date.now() + THIRTY_DAYS);
    expect(statusAuthTokenCookies(r1)).toHaveLength(1);

    const r2 = await app.request('/status', { headers: cookie(over.token) });
    expect(await expiresAtMs(db, over.token)).toBe(overBefore);
    expect(statusAuthCookies(r2)).toHaveLength(0);
  });

  it('2.2.11: no cookie and no bearer is 401 and writes no session row', async () => {
    const res = await app.request('/status');
    expect(res.status).toBe(401);
    expect(await db.select().from(sessions)).toHaveLength(0);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.2.12: a cookie that matches no session is 401 and creates no row', async () => {
    const res = await app.request('/status', { headers: cookie('not-a-real-session-token') });
    expect(res.status).toBe(401);
    expect(await db.select().from(sessions)).toHaveLength(0);
    expect(statusAuthTokenCookies(res)).toHaveLength(0);
  });
});

describe('the renewal cookie follows config.cookieSecure', () => {
  it('2.3.6: with cookieSecure true the renewal Set-Cookie has Secure', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    expect(testDeps(db).config.cookieSecure).toBe(true);
    const res = await app.request('/status', { headers: cookie(s.token) });
    const [c] = statusAuthCookies(res);
    expect(c).toMatch(/;\s*Secure(;|$)/);
  });

  it('2.3.7: with cookieSecure false (COOKIE_INSECURE=1) it has no Secure', async () => {
    process.env.COOKIE_INSECURE = '1';
    const s = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    const [c] = statusAuthCookies(res);
    expect(c).toBeDefined();
    expect(c).not.toMatch(/;\s*Secure(;|$)/);
  });
});

describe('requests that are not a signed-in session renew nothing', () => {
  async function mintApiToken(role: 'admin' | 'user'): Promise<string> {
    const admin = await mintSession(db, 'admin', THIRTY_DAYS);
    const res = await app.request('/tokens', {
      method: 'POST',
      headers: { ...cookie(admin.token), 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: `t-${role}`, role }),
    });
    if (res.status !== 201) throw new Error(`mint failed: ${res.status}`);
    return ((await res.json()) as { token: string }).token;
  }

  it('2.4.1 / 2.4.2: a valid sts_ bearer, no cookie: 200, no status_auth cookie, no session row touched', async () => {
    const raw = await mintApiToken('user');
    const rowsBefore = await db.select().from(sessions);
    const res = await app.request('/status', { headers: { Authorization: `Bearer ${raw}` } });
    expect(res.status).toBe(200);
    expect(statusAuthCookies(res)).toHaveLength(0);
    expect(await db.select().from(sessions)).toEqual(rowsBefore);
  });

  it('2.4.3: AUTH_DISABLED: 200, no status_auth cookie', async () => {
    process.env.AUTH_DISABLED = '1';
    const res = await app.request('/status');
    expect(res.status).toBe(200);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.4.4: AUTH_DISABLED with a 10-day session cookie also sent: no cookie, expires_at unchanged', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    process.env.AUTH_DISABLED = '1';
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(statusAuthCookies(res)).toHaveLength(0);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it('2.4.5: the peer token on /snapshot: 200, no status_auth cookie', async () => {
    const res = await app.request('/snapshot', { headers: { Authorization: 'Bearer peer-secret' } });
    expect(res.status).toBe(200);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it("2.4.6 / 2.4.7: a pending user's session with 10 days left: 401, no cookie, expires_at unchanged", async () => {
    const s = await mintSession(db, 'pending', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(401);
    expect(statusAuthCookies(res)).toHaveLength(0);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it("2.4.8: a host's own AuthGate returning plain { tier, user, token }: 200, no Set-Cookie", async () => {
    // The same header gate as test/auth-gate.test.ts (left unchanged there).
    const headerGate: AuthGate = {
      async authenticate(req) {
        return req.header('X-Test-User') === 'admin' ? { tier: 'admin', user: null, token: null } : null;
      },
    };
    for (const binding of [requireAuth(headerGate), requireAuth(headerGate, { cookieSecure: true })]) {
      const host = new Hono<{ Variables: AuthVars }>();
      host.use('*', binding);
      host.get('/read', (c) => c.json({ ok: true }));
      const res = await host.request('/read', { headers: { 'X-Test-User': 'admin' } });
      expect(res.status).toBe(200);
      expect(setCookies(res)).toHaveLength(0);
    }
  });

  it('a gate that reports a renewal to a requireAuth given no cookie config fails loudly (500), not silently', async () => {
    const renewingGate: AuthGate = {
      async authenticate() {
        return { tier: 'admin', user: null, token: null, renewedSession: 'tok' };
      },
    };
    const host = new Hono<{ Variables: AuthVars }>();
    host.use('*', requireAuth(renewingGate));
    host.get('/read', (c) => c.json({ ok: true }));
    const res = await host.request('/read');
    expect(res.status).toBe(500);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });
});

describe('GET /auth/me renews by the same rule', () => {
  it('2.5.1-3: 10 days left: the user is returned, expires_at slides to 30 days, the cookie is re-set', async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    const body = (await res.json()) as { user: { id: string } | null };
    expect(body.user?.id).toBe(s.userId);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    const set = statusAuthCookies(res);
    expect(set).toHaveLength(1);
    expect(set[0]!.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(set[0]).toMatch(/;\s*Max-Age=2592000(;|$)/);
  });

  it('2.5.4 / 2.5.5: 20 days left: the user is returned, expires_at unchanged, no cookie', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    const body = (await res.json()) as { user: { id: string } | null };
    expect(body.user?.id).toBe(s.userId);
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.5.6: no cookie: { user: null }, no cookie', async () => {
    const res = await app.request('/auth/me');
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ user: null });
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.5.7: an expired session: no user, the row removed, no token cookie', async () => {
    const s = await mintSession(db, 'admin', -1000);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ user: null });
    expect(await sessionRow(db, s.token)).toBeUndefined();
    expect(statusAuthTokenCookies(res)).toHaveLength(0);
  });

  it("2.5.8: a pending user's session with 10 days left is not renewed and gets no cookie", async () => {
    const s = await mintSession(db, 'pending', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    const body = (await res.json()) as { user: { id: string; role: string } | null };
    expect(body.user?.role).toBe('pending');
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.5.9: twice in a row at 10 days left: the second request changes nothing and sets no cookie', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const first = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(statusAuthTokenCookies(first)).toHaveLength(1);
    const renewed = await expiresAtMs(db, s.token);
    const second = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(await expiresAtMs(db, s.token)).toBe(renewed);
    expect(statusAuthCookies(second)).toHaveLength(0);
  });
});

describe('the auth store renewal', () => {
  it('renewSession is false and writes nothing for a session that is not due, unknown, or expired', async () => {
    const auth = createLibsqlStorage(db).auth;
    const fresh = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, fresh.token);
    expect(await auth.renewSession(fresh.token)).toBe(false);
    expect(await expiresAtMs(db, fresh.token)).toBe(before);
    expect(await auth.renewSession('unknown-token')).toBe(false);
    const expired = await mintSession(db, 'admin', -1000);
    expect(await auth.renewSession(expired.token)).toBe(false);
  });

  it('two concurrent renewals of a due session extend it once and both report no error', async () => {
    const auth = createLibsqlStorage(db).auth;
    const s = await mintSession(db, 'admin', 10 * DAY);
    const results = await Promise.all([auth.renewSession(s.token), auth.renewSession(s.token)]);
    expect(results.filter(Boolean)).toHaveLength(1);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
  });
});
