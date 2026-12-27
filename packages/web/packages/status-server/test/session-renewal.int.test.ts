import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { createHash } from 'node:crypto';
import { Hono } from 'hono';
import { serve, type ServerType } from '@hono/node-server';
import { eq } from 'drizzle-orm';
import { createApp } from '../src/app';
import { streamRoutes } from '../src/routes/stream';
import { createLibsqlStorage } from '../src/libsql';
import { sessions } from '../src/libsql/schema';
import { requireAuth, type AuthVars } from '../src/middleware/auth';
import { resetSessionCookie } from '../src/auth/cookie';
import type { AuthGate } from '../src/auth/port';
import { resolveUserSession } from '../src/auth/session';
import type { UserRole } from '../src/storage/ports';
import { freshDb, type Db } from './helpers/db';
import { testDeps } from './helpers/storage';

// The sliding session (cookbook status/service/auth: session-sliding-renewal,
// session-renewal-throttled, session-use-resets-cookie, session-renewal-signed-in-only;
// middleware: require-auth-resets-session-cookie; routes: auth-me-renews-session).
// Every signed-in session use re-sets the `status_auth` cookie with Max-Age equal to
// the session's remaining server lifetime; only a use with under 15 days left writes
// the table. Sessions are minted with a chosen lifetime through
// `createSession(userId, ttlMs)`; only the renewal's cookie test fakes the clock (Date
// alone), to cross a second between the store's write and the cookie. Test names carry
// the sign-in-sticks phase 2 case ids.

const DAY = 24 * 60 * 60 * 1000;
const THIRTY_DAYS = 30 * DAY;
const MINUTE = 60 * 1000;
const THIRTY_DAYS_S = THIRTY_DAYS / 1000;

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

/** The one `status_auth` Set-Cookie of a response (fails when there is not exactly one). */
function theStatusAuthCookie(res: Response): string {
  const set = statusAuthCookies(res);
  expect(set).toHaveLength(1);
  return set[0]!;
}

/** The Max-Age of a Set-Cookie header, in seconds. */
function maxAgeOf(setCookie: string): number {
  const m = /;\s*Max-Age=(-?\d+)(;|$)/.exec(setCookie);
  if (!m) throw new Error(`no Max-Age in ${setCookie}`);
  return Number(m[1]);
}

function cookie(token: string): { Cookie: string } {
  return { Cookie: `status_auth=${token}` };
}

function expectNear(actualMs: number, expectedMs: number): void {
  expect(Math.abs(actualMs - expectedMs)).toBeLessThan(MINUTE);
}

function expectMaxAgeNear(setCookie: string, expectedMs: number): void {
  expect(Math.abs(maxAgeOf(setCookie) * 1000 - expectedMs)).toBeLessThan(MINUTE);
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

describe('2.2 a signed-in session behind requireAuth renews with under 15 days left', () => {
  it('2.2.1: 10 days left, GET /status: 200 and expires_at within one minute of now + 30 days', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
  });

  it('2.2.2: 20 days left, GET /status: 200 and expires_at unchanged', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it('2.2.3: the renewed session, a second GET /status straight after: expires_at unchanged by it', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    await app.request('/status', { headers: cookie(s.token) });
    const renewed = await expiresAtMs(db, s.token);
    const second = await app.request('/status', { headers: cookie(s.token) });
    expect(second.status).toBe(200);
    expect(await expiresAtMs(db, s.token)).toBe(renewed);
  });

  it('2.2.4: a session minted already expired: 401 and the session row removed', async () => {
    const s = await mintSession(db, 'admin', -1000);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(401);
    expect(await sessionRow(db, s.token)).toBeUndefined();
  });

  it("2.2.5: cookie plus `Authorization: Bearer <same token>` (statussite's BFF), 10 days left: renewed", async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const res = await app.request('/status', {
      headers: { ...cookie(s.token), Authorization: `Bearer ${s.token}` },
    });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
  });

  it('2.2.6: just under 15 days left (15 days minus a minute) renews', async () => {
    const s = await mintSession(db, 'admin', 15 * DAY - MINUTE);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
  });

  it('2.2.7: just over 15 days left (15 days plus a minute) does not renew', async () => {
    const s = await mintSession(db, 'admin', 15 * DAY + MINUTE);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it('2.2.8: renewal keeps the token (same row, same hash, no new row) and the same token still works', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await sessionRow(db, s.token);
    const first = await app.request('/status', { headers: cookie(s.token) });
    expect(first.status).toBe(200);
    const after = await sessionRow(db, s.token);
    expect(after?.id).toBe(before?.id);
    expect(after?.tokenHash).toBe(hashOf(s.token));
    expect(await db.select().from(sessions).where(eq(sessions.userId, s.userId))).toHaveLength(1);
    expect(theStatusAuthCookie(first).startsWith(`status_auth=${s.token};`)).toBe(true);
    const again = await app.request('/snapshot', { headers: cookie(s.token) });
    expect(again.status).toBe(200);
  });

  it('2.2.9: a viewer session with 10 days left renews, as an admin one does', async () => {
    const v = await mintSession(db, 'viewer', 10 * DAY);
    const a = await mintSession(db, 'admin', 10 * DAY);
    for (const s of [v, a]) {
      const res = await app.request('/status', { headers: cookie(s.token) });
      expect(res.status).toBe(200);
      expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    }
  });

  it("2.2.10: renewing one session leaves another user's and the same user's other session alone", async () => {
    const auth = createLibsqlStorage(db).auth;
    const s = await mintSession(db, 'admin', 10 * DAY);
    const other = await mintSession(db, 'viewer', 10 * DAY);
    const sibling = await auth.createSession(s.userId, 10 * DAY);
    const otherBefore = await expiresAtMs(db, other.token);
    const siblingBefore = await expiresAtMs(db, sibling);
    await app.request('/status', { headers: cookie(s.token) });
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    expect(await expiresAtMs(db, other.token)).toBe(otherBefore);
    expect(await expiresAtMs(db, sibling)).toBe(siblingBefore);
  });

  it('2.2.11: a bearer-only user session token (no cookie), 10 days left: the default gate does not resolve it, so 401 and nothing renewed', async () => {
    // The default gate reads a session from the cookie only; a non-`sts_` bearer is
    // the BFF's inert copy of it (recorded as an assumption of the phase).
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: { Authorization: `Bearer ${s.token}` } });
    expect(res.status).toBe(401);
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.2.12: an unknown or garbage session token: 401, nothing written', async () => {
    await mintSession(db, 'admin', 10 * DAY);
    const rowsBefore = await db.select().from(sessions);
    const res = await app.request('/status', { headers: cookie('not-a-real-session-token') });
    expect(res.status).toBe(401);
    expect(await db.select().from(sessions)).toEqual(rowsBefore);
    expect(statusAuthTokenCookies(res)).toHaveLength(0);
  });
});

describe('2.3 every signed-in session use re-sets status_auth with its remaining lifetime', () => {
  it('2.3.1: renewed (10 days): Set-Cookie status_auth=<token sent>; Max-Age=2592000; HttpOnly; SameSite=Lax; Path=/', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    const c = theStatusAuthCookie(res);
    expect(c.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(c).toMatch(/;\s*Max-Age=2592000(;|$)/);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(c).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(c).toMatch(/;\s*Path=\/(;|$)/);
  });

  it('2.3.2: with config.cookieSecure true the Set-Cookie also has Secure', async () => {
    expect(testDeps(db).config.cookieSecure).toBe(true);
    const s = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(theStatusAuthCookie(res)).toMatch(/;\s*Secure(;|$)/);
  });

  it('2.3.3: with config.cookieSecure false (COOKIE_INSECURE=1) the Set-Cookie has no Secure', async () => {
    process.env.COOKIE_INSECURE = '1';
    app = createApp(testDeps(db));
    expect(testDeps(db).config.cookieSecure).toBe(false);
    const s = await mintSession(db, 'admin', 10 * DAY);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(theStatusAuthCookie(res)).not.toMatch(/;\s*Secure(;|$)/);
  });

  it('2.3.4: 20 days left: Set-Cookie status_auth=<token sent> with Max-Age within one minute of 20 days; expires_at unchanged', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    const c = theStatusAuthCookie(res);
    expect(c.startsWith(`status_auth=${s.token};`)).toBe(true);
    expectMaxAgeNear(c, 20 * DAY);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it('2.3.5: an expired session (401): no Set-Cookie setting status_auth to a token', async () => {
    const s = await mintSession(db, 'admin', -1000);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(401);
    expect(statusAuthTokenCookies(res)).toHaveLength(0);
  });

  it('2.3.6: a renewal then an immediate second use: the second Max-Age is still about 30 days, expires_at unchanged', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const first = await app.request('/status', { headers: cookie(s.token) });
    expect(maxAgeOf(theStatusAuthCookie(first))).toBe(THIRTY_DAYS_S);
    const renewed = await expiresAtMs(db, s.token);
    const second = await app.request('/status', { headers: cookie(s.token) });
    expect(second.status).toBe(200);
    expectMaxAgeNear(theStatusAuthCookie(second), THIRTY_DAYS);
    expect(await expiresAtMs(db, s.token)).toBe(renewed);
  });

  it('2.3.7: the cookie value on the response is the token the request sent (cookie plus the BFF bearer)', async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const res = await app.request('/status', {
      headers: { ...cookie(s.token), Authorization: `Bearer ${s.token}` },
    });
    const c = theStatusAuthCookie(res);
    expect(c.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(c).toMatch(/;\s*Max-Age=2592000(;|$)/);
  });

  it('2.3.10: sign-in (POST /auth/signup) still sets a full 30-day status_auth cookie', async () => {
    const res = await app.request('/auth/signup', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'new-user@test.local', password: 'password123', displayName: 'New' }),
    });
    expect(res.status).toBe(201);
    const c = theStatusAuthCookie(res);
    expect(c).toMatch(/^status_auth=[^;]+;/);
    expect(c).toMatch(/;\s*Max-Age=2592000(;|$)/);
    expect(c).toMatch(/;\s*HttpOnly(;|$)/);
  });

  it('2.3.11: an accepted session close to expiry (30 seconds left) gets a positive Max-Age', async () => {
    const s = await mintSession(db, 'admin', 30 * 1000);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(maxAgeOf(theStatusAuthCookie(res))).toBeGreaterThan(0);
  });
});

// The `status_auth` cookie requireAuth prepares on the context reaches the browser
// only through a response the context builds (middleware:
// require-auth-cookie-reaches-every-route; routes: stream-carries-session-cookie;
// mcp: mcp-forwards-prepared-cookies). Each case is a use that renews (10 days left:
// Max-Age 2592000) and one that does not (20 days left: Max-Age its remaining life).
const USES = [
  { name: 'a renewing use (10 days left)', ttl: 10 * DAY, renews: true },
  { name: 'a use that does not renew (20 days left)', ttl: 20 * DAY, renews: false },
] as const;

/** The one `status_auth` Set-Cookie carries the same token with Max-Age the session's
 *  remaining lifetime after the use, and the row's expiry moved only on a renewal. */
async function expectSessionCookie(res: Response, s: Minted, use: (typeof USES)[number]): Promise<void> {
  const set = theStatusAuthCookie(res);
  expect(set.startsWith(`status_auth=${s.token};`)).toBe(true);
  if (use.renews) {
    expect(maxAgeOf(set)).toBe(THIRTY_DAYS_S);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
  } else {
    expectMaxAgeNear(set, use.ttl);
    expectNear(await expiresAtMs(db, s.token), Date.now() + use.ttl);
  }
}

describe('routes that answer outside the plain JSON path carry the session cookie on every signed-in use', () => {
  it('the SSE stream (GET /live/stream) carries the session cookie on every signed-in use', async () => {
    for (const use of USES) {
      const s = await mintSession(db, 'admin', use.ttl);
      const res = await app.request('/live/stream', { headers: cookie(s.token) });
      try {
        expect(res.status, use.name).toBe(200);
        expect(res.headers.get('content-type')).toContain('text/event-stream');
        await expectSessionCookie(res, s, use);
      } finally {
        await res.body?.cancel();
      }
    }
  });

  it('the SSE stream carries the session cookie in a host whose middleware never touches c.res first', async () => {
    // createApp's CORS middleware reads c.res before the route runs, after which Hono
    // merges prepared headers even into a raw Response; a bare host does not, so this
    // is the case that needs the stream to answer through the context.
    const deps = testDeps(db);
    const host = new Hono<{ Variables: AuthVars }>();
    host.use('*', requireAuth(deps.auth, deps.config));
    host.route('/', streamRoutes(deps.storage, undefined, deps.config));
    for (const use of USES) {
      const s = await mintSession(db, 'admin', use.ttl);
      const res = await host.request('/live/stream', { headers: cookie(s.token) });
      try {
        expect(res.status, use.name).toBe(200);
        await expectSessionCookie(res, s, use);
      } finally {
        await res.body?.cancel();
      }
    }
  });

  it('/mcp carries the session cookie through the raw Node response on every signed-in use', async () => {
    // /mcp's transport writes the raw Node response, so this needs a real node server.
    let server: ServerType | undefined;
    try {
      const baseUrl = await new Promise<string>((resolve) => {
        server = serve({ fetch: app.fetch, port: 0, hostname: '127.0.0.1' }, (info) => {
          // The transport's DNS-rebinding guard checks the Host header (ephemeral port).
          process.env.MCP_ALLOWED_HOSTS = `127.0.0.1:${info.port}`;
          resolve(`http://127.0.0.1:${info.port}`);
        });
      });
      for (const use of USES) {
        const s = await mintSession(db, 'admin', use.ttl);
        const res = await fetch(`${baseUrl}/mcp`, {
          method: 'POST',
          headers: {
            ...cookie(s.token),
            'content-type': 'application/json',
            accept: 'application/json, text/event-stream',
          },
          body: JSON.stringify({
            jsonrpc: '2.0',
            id: 1,
            method: 'initialize',
            params: { protocolVersion: '2025-03-26', capabilities: {}, clientInfo: { name: 'session-cookie-test', version: '1.0.0' } },
          }),
        });
        try {
          expect(res.status, use.name).toBe(200);
          await expectSessionCookie(res, s, use);
        } finally {
          await res.body?.cancel();
        }
      }
    } finally {
      delete process.env.MCP_ALLOWED_HOSTS;
      await new Promise<void>((resolve) => (server ? server.close(() => resolve()) : resolve()));
    }
  });
});

describe('2.4 requests that are not a signed-in session renew nothing and get no cookie', () => {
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

  it('2.4.1: a valid sts_ API token as bearer, no cookie: 200 and no Set-Cookie for status_auth', async () => {
    const raw = await mintApiToken('user');
    const res = await app.request('/status', { headers: { Authorization: `Bearer ${raw}` } });
    expect(res.status).toBe(200);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.4.2: AUTH_DISABLED on: 200 and no Set-Cookie for status_auth (even with a 10-day session cookie sent)', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    process.env.AUTH_DISABLED = '1';
    app = createApp(testDeps(db));
    const bare = await app.request('/status');
    expect(bare.status).toBe(200);
    expect(statusAuthCookies(bare)).toHaveLength(0);
    const withCookie = await app.request('/status', { headers: cookie(s.token) });
    expect(withCookie.status).toBe(200);
    expect(statusAuthCookies(withCookie)).toHaveLength(0);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it('2.4.3: the peer token on /snapshot: no Set-Cookie for status_auth', async () => {
    const res = await app.request('/snapshot', { headers: { Authorization: 'Bearer peer-secret' } });
    expect(res.status).toBe(200);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it("2.4.4: a pending user's session with 10 days left: 401, no Set-Cookie for status_auth, expires_at unchanged", async () => {
    const s = await mintSession(db, 'pending', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/status', { headers: cookie(s.token) });
    expect(res.status).toBe(401);
    expect(statusAuthCookies(res)).toHaveLength(0);
    expect(await expiresAtMs(db, s.token)).toBe(before);
  });

  it("2.4.5: a host's own AuthGate returning plain { tier, user, token } (auth-gate.test.ts's header gate): 200, no Set-Cookie", async () => {
    // The same header gate as test/auth-gate.test.ts, which is unchanged since the phase
    // began: it still wires requireAuth(gate) with one argument.
    const headerGate: AuthGate = {
      async authenticate(req) {
        return req.header('X-Test-User') === 'admin' ? { tier: 'admin', user: null, token: null } : null;
      },
    };
    for (const cookieSecure of [true, false]) {
      const host = new Hono<{ Variables: AuthVars }>();
      host.use('*', requireAuth(headerGate, { cookieSecure }));
      host.get('/read', (c) => c.json({ ok: true }));
      const res = await host.request('/read', { headers: { 'X-Test-User': 'admin' } });
      expect(res.status).toBe(200);
      expect(setCookies(res)).toHaveLength(0);
    }
  });

  it('2.4.7: an sts_ bearer alongside a signed-in user cookie resolves by the cookie (cookie first); an sts_ bearer alone writes no session row', async () => {
    const raw = await mintApiToken('user');
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const both = await app.request('/status', { headers: { ...cookie(s.token), Authorization: `Bearer ${raw}` } });
    expect(both.status).toBe(200);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    expect(theStatusAuthCookie(both).startsWith(`status_auth=${s.token};`)).toBe(true);

    const rowsBefore = await db.select().from(sessions);
    const alone = await app.request('/status', { headers: { Authorization: `Bearer ${raw}` } });
    expect(alone.status).toBe(200);
    expect(await db.select().from(sessions)).toEqual(rowsBefore);
    expect(statusAuthCookies(alone)).toHaveLength(0);
  });

  it('2.4.8: no cookie and no token on a protected route: 401, no Set-Cookie', async () => {
    const res = await app.request('/status');
    expect(res.status).toBe(401);
    expect(statusAuthCookies(res)).toHaveLength(0);
    expect(await db.select().from(sessions)).toHaveLength(0);
  });

  it('2.4.9: a gate that reports no session use leaves requireAuth assigning tier, user and token exactly as before', async () => {
    const user = { id: 'u1', email: 'u1@test.local', displayName: 'U1', role: 'viewer' as const };
    const gate: AuthGate = {
      async authenticate() {
        return { tier: 'view', user, token: null };
      },
    };
    const host = new Hono<{ Variables: AuthVars }>();
    host.use('*', requireAuth(gate, { cookieSecure: true }));
    host.get('/who', (c) => c.json({ tier: c.get('tier'), user: c.get('user'), token: c.get('token') }));
    const res = await host.request('/who');
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ tier: 'view', user, token: null });
    expect(setCookies(res)).toHaveLength(0);
  });

  it('requireAuth without its cookie config defaults to cookieSecure true: a signed-in use sets status_auth with Secure', async () => {
    // A one-argument requireAuth(gate), as a host wired it before the sliding session,
    // still type-checks; a session its gate reports is re-set with the safe default.
    const token = 'one-argument-session-token';
    const gate: AuthGate = {
      async authenticate() {
        return {
          tier: 'view',
          user: null,
          token: null,
          session: { token, expiresAt: new Date(Date.now() + 10 * DAY), renewed: true },
        };
      },
    };
    const host = new Hono<{ Variables: AuthVars }>();
    host.use('*', requireAuth(gate));
    host.get('/read', (c) => c.json({ ok: true }));
    const res = await host.request('/read');
    expect(res.status).toBe(200);
    const c = theStatusAuthCookie(res);
    expect(c.startsWith(`status_auth=${token};`)).toBe(true);
    expect(c).toMatch(/;\s*Secure(;|$)/i);
  });
});

describe('2.5 GET /auth/me renews and re-sets by the same rule', () => {
  it('2.5.1: 10 days left: the user is returned, expires_at within one minute of now + 30 days, status_auth set with Max-Age=2592000', async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    const body = (await res.json()) as { user: { id: string } | null };
    expect(body.user?.id).toBe(s.userId);
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
    const c = theStatusAuthCookie(res);
    expect(c.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(c).toMatch(/;\s*Max-Age=2592000(;|$)/);
  });

  it('2.5.2: 20 days left: the user is returned, expires_at unchanged, status_auth set with Max-Age within one minute of 20 days', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    const body = (await res.json()) as { user: { id: string } | null };
    expect(body.user?.id).toBe(s.userId);
    expect(await expiresAtMs(db, s.token)).toBe(before);
    const c = theStatusAuthCookie(res);
    expect(c.startsWith(`status_auth=${s.token};`)).toBe(true);
    expectMaxAgeNear(c, 20 * DAY);
  });

  it('2.5.3: no cookie: { user: null } and no Set-Cookie for status_auth', async () => {
    const res = await app.request('/auth/me');
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ user: null });
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.5.4: an expired session: { user: null }, no token cookie, and the row removed', async () => {
    const s = await mintSession(db, 'admin', -1000);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ user: null });
    expect(await sessionRow(db, s.token)).toBeUndefined();
    expect(statusAuthTokenCookies(res)).toHaveLength(0);
  });

  it("2.5.5: a pending user's session with 10 days left: no renewal and no status_auth cookie", async () => {
    const s = await mintSession(db, 'pending', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/auth/me', { headers: cookie(s.token) });
    const body = (await res.json()) as { user: { id: string; role: string } | null };
    expect(body.user?.role).toBe('pending');
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.5.6: a bearer-only user session token: /auth/me reads the session from the cookie only, so no user, no renewal, no cookie', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    const before = await expiresAtMs(db, s.token);
    const res = await app.request('/auth/me', { headers: { Authorization: `Bearer ${s.token}` } });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ user: null });
    expect(await expiresAtMs(db, s.token)).toBe(before);
    expect(statusAuthCookies(res)).toHaveLength(0);
  });

  it('2.5.7: the response body shape is the same renewed or not', async () => {
    const renewing = await mintSession(db, 'viewer', 10 * DAY);
    const fresh = await mintSession(db, 'viewer', 20 * DAY);
    const a = (await (await app.request('/auth/me', { headers: cookie(renewing.token) })).json()) as {
      user: Record<string, unknown>;
    };
    const b = (await (await app.request('/auth/me', { headers: cookie(fresh.token) })).json()) as {
      user: Record<string, unknown>;
    };
    expect(Object.keys(a).sort()).toEqual(Object.keys(b).sort());
    expect(Object.keys(a.user).sort()).toEqual(Object.keys(b.user).sort());
    expect(a.user.id).toBe(renewing.userId);
  });

  it('2.5.8: the /auth/me cookie carries the sign-in attributes, Secure following config.cookieSecure', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const secure = theStatusAuthCookie(await app.request('/auth/me', { headers: cookie(s.token) }));
    expect(secure).toMatch(/;\s*HttpOnly(;|$)/);
    expect(secure).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(secure).toMatch(/;\s*Path=\/(;|$)/);
    expect(secure).toMatch(/;\s*Secure(;|$)/);

    process.env.COOKIE_INSECURE = '1';
    app = createApp(testDeps(db));
    const insecure = theStatusAuthCookie(await app.request('/auth/me', { headers: cookie(s.token) }));
    expect(insecure.startsWith(`status_auth=${s.token};`)).toBe(true);
    expect(insecure).toMatch(/;\s*HttpOnly(;|$)/);
    expect(insecure).toMatch(/;\s*SameSite=Lax(;|$)/);
    expect(insecure).toMatch(/;\s*Path=\/(;|$)/);
    expect(insecure).not.toMatch(/;\s*Secure(;|$)/);
  });

  it('2.5.1 (twice): a second /auth/me straight after a renewal writes nothing and re-sets about 30 days', async () => {
    const s = await mintSession(db, 'admin', 10 * DAY);
    await app.request('/auth/me', { headers: cookie(s.token) });
    const renewed = await expiresAtMs(db, s.token);
    const second = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(await expiresAtMs(db, s.token)).toBe(renewed);
    expectMaxAgeNear(theStatusAuthCookie(second), THIRTY_DAYS);
  });
});

describe('two due requests at once', () => {
  it('status-server-auth-050: two concurrent due requests both set status_auth with Max-Age within a second of 2592000', async () => {
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const responses = await Promise.all([
      app.request('/status', { headers: cookie(s.token) }),
      app.request('/auth/me', { headers: cookie(s.token) }),
    ]);
    for (const res of responses) {
      expect(res.status).toBe(200);
      expect(Math.abs(maxAgeOf(theStatusAuthCookie(res)) - THIRTY_DAYS_S)).toBeLessThanOrEqual(1);
    }
    expectNear(await expiresAtMs(db, s.token), Date.now() + THIRTY_DAYS);
  });
});

describe('the auth store renewal', () => {
  it('renewSession writes nothing for a session that is not due (reporting its stored expiry, not renewed) and is null for one unknown or expired', async () => {
    const auth = createLibsqlStorage(db).auth;
    const fresh = await mintSession(db, 'admin', 20 * DAY);
    const before = await expiresAtMs(db, fresh.token);
    const notDue = await auth.renewSession(fresh.token);
    expect(notDue?.renewed).toBe(false);
    expect(notDue?.expiresAt.getTime()).toBe(before);
    expect(await expiresAtMs(db, fresh.token)).toBe(before);
    expect(await auth.renewSession('unknown-token')).toBeNull();
    const expired = await mintSession(db, 'admin', -1000);
    expect(await auth.renewSession(expired.token)).toBeNull();
  });

  it('two concurrent renewals of a due session extend it once and both report the stored expiry', async () => {
    const auth = createLibsqlStorage(db).auth;
    const s = await mintSession(db, 'admin', 10 * DAY);
    const results = await Promise.all([auth.renewSession(s.token), auth.renewSession(s.token)]);
    expect(results.filter((r) => r?.renewed)).toHaveLength(1);
    const stored = await expiresAtMs(db, s.token);
    expectNear(stored, Date.now() + THIRTY_DAYS);
    for (const r of results) expect(r?.expiresAt.getTime()).toBe(stored);
  });
});

describe('the renewed expiry has one clock', () => {
  it('renewSession returns exactly the expires_at it stored', async () => {
    const auth = createLibsqlStorage(db).auth;
    const s = await mintSession(db, 'admin', 10 * DAY);
    const written = await auth.renewSession(s.token);
    expect(written?.renewed).toBe(true);
    expect(written!.expiresAt).toBeInstanceOf(Date);
    expect(written!.expiresAt.getTime()).toBe(await expiresAtMs(db, s.token));
  });

  it('resolveUserSession reports the stored expires_at after a renewal, never a later one', async () => {
    const auth = createLibsqlStorage(db).auth;
    const s = await mintSession(db, 'viewer', 10 * DAY);
    const session = await resolveUserSession(auth, s.token);
    expect(session?.signedIn?.renewed).toBe(true);
    expect(session!.signedIn!.expiresAt.getTime()).toBe(await expiresAtMs(db, s.token));
  });

  it('status-server-auth-049: the renewing use sets Max-Age exactly 2592000 when the clock crosses a second after the store write', async () => {
    const base = createLibsqlStorage(db).auth;
    const s = await mintSession(db, 'viewer', 10 * DAY);
    vi.useFakeTimers({ toFake: ['Date'] });
    try {
      // 900 ms past a second: the store keeps the second below renewal time + 30 days,
      // then the clock moves 300 ms on, across the next second, before the cookie.
      const renewedAt = Math.floor(Date.now() / 1000) * 1000 + 900;
      vi.setSystemTime(renewedAt);
      const auth = {
        ...base,
        async renewSession(token: string) {
          const written = await base.renewSession(token);
          vi.setSystemTime(renewedAt + 300);
          return written;
        },
      };
      const session = await resolveUserSession(auth, s.token);
      expect(session?.signedIn?.renewed).toBe(true);
      expect(session!.signedIn!.expiresAt.getTime()).toBe(Math.floor((renewedAt + THIRTY_DAYS) / 1000) * 1000);
      const probe = new Hono();
      probe.get('/', (c) => {
        resetSessionCookie(c, session!.signedIn!, { cookieSecure: true });
        return c.text('ok');
      });
      const res = await probe.request('/');
      expect(maxAgeOf(theStatusAuthCookie(res))).toBe(THIRTY_DAYS_S);
    } finally {
      vi.useRealTimers();
    }
  });
});

// A response carrying the re-set session cookie is never shared-cacheable (cookbook
// status/service/middleware: require-auth-cookie-response-private, vectors 028-029;
// routes: auth-me-renews-session, vector 8c; mcp: mcp-forwards-prepared-cookies,
// vector status-server-mcp-022). Phase 4 review finding phase4-review-h/F1.
describe('a response that re-sets the session cookie is never shared-cacheable', () => {
  /** The response's Cache-Control directives, lowercased. */
  function directives(res: Response): string[] {
    return (res.headers.get('Cache-Control') ?? '').split(',').map((d) => d.trim().toLowerCase()).filter(Boolean);
  }

  it('status-server-middleware-028: a signed-in response that re-sets the cookie is never shared-cacheable (badge.svg, /errors, /analytics)', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    for (const [path, maxAge] of [['/status/badge.svg', 'max-age=60'], ['/errors', 'max-age=30'], ['/analytics', 'max-age=30']] as const) {
      const res = await app.request(path, { headers: cookie(s.token) });
      expect(res.status, path).toBe(200);
      expect(statusAuthTokenCookies(res), path).toHaveLength(1);
      expect(directives(res), path).toContain('private');
      expect(directives(res), path).toContain(maxAge);
      expect(directives(res), path).not.toContain('public');
    }
  });

  it('status-server-middleware-028: a signed-in response whose route declares no Cache-Control gets private; no-store stays', async () => {
    const s = await mintSession(db, 'admin', 20 * DAY);
    const status = await app.request('/status', { headers: cookie(s.token) });
    expect(status.status).toBe(200);
    expect(status.headers.get('Cache-Control')).toBe('private');
    const tokens = await app.request('/tokens', { headers: cookie(s.token) });
    expect(tokens.status).toBe(200);
    expect(tokens.headers.get('Cache-Control')).toBe('no-store');
  });

  it('status-server-middleware-029: a response that sets no cookie keeps its own Cache-Control', async () => {
    const admin = await mintSession(db, 'admin', THIRTY_DAYS);
    const minted = await app.request('/tokens', {
      method: 'POST',
      headers: { ...cookie(admin.token), 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 't-cache', role: 'user' }),
    });
    expect(minted.status).toBe(201);
    const raw = ((await minted.json()) as { token: string }).token;
    const badge = await app.request('/status/badge.svg', { headers: { Authorization: `Bearer ${raw}` } });
    expect(badge.status).toBe(200);
    expect(statusAuthCookies(badge)).toHaveLength(0);
    expect(badge.headers.get('Cache-Control')).toBe('public, max-age=60');
    const health = await app.request('/health');
    expect(health.status).toBe(200);
    expect(statusAuthCookies(health)).toHaveLength(0);
    expect(health.headers.get('Cache-Control')).toBeNull();
  });

  it('routes 8c: GET /auth/me that re-sets the cookie carries Cache-Control private; with no cookie it sets neither', async () => {
    const s = await mintSession(db, 'viewer', 20 * DAY);
    const signed = await app.request('/auth/me', { headers: cookie(s.token) });
    expect(statusAuthTokenCookies(signed)).toHaveLength(1);
    expect(signed.headers.get('Cache-Control')).toBe('private');
    const anon = await app.request('/auth/me');
    expect(statusAuthCookies(anon)).toHaveLength(0);
    expect(anon.headers.get('Cache-Control')).toBeNull();
  });

  it('status-server-mcp-022: /mcp responses that carry the session cookie are never shared-cacheable', async () => {
    let server: ServerType | undefined;
    try {
      const baseUrl = await new Promise<string>((resolve) => {
        server = serve({ fetch: app.fetch, port: 0, hostname: '127.0.0.1' }, (info) => {
          process.env.MCP_ALLOWED_HOSTS = `127.0.0.1:${info.port}`;
          resolve(`http://127.0.0.1:${info.port}`);
        });
      });
      const s = await mintSession(db, 'admin', 20 * DAY);
      const init = await fetch(`${baseUrl}/mcp`, {
        method: 'POST',
        headers: { ...cookie(s.token), 'content-type': 'application/json', accept: 'application/json, text/event-stream' },
        body: JSON.stringify({
          jsonrpc: '2.0',
          id: 1,
          method: 'initialize',
          params: { protocolVersion: '2025-03-26', capabilities: {}, clientInfo: { name: 'cache-test', version: '1.0.0' } },
        }),
      });
      try {
        expect(init.status).toBe(200);
        expect(statusAuthTokenCookies(init)).toHaveLength(1);
        // The transport's own event-stream value, made private.
        expect(init.headers.get('Cache-Control')).toBe('no-cache, no-transform, private');
      } finally {
        await init.body?.cancel();
      }
      // A POST that does not accept the event stream: the transport refuses it with
      // a JSON error and writes no Cache-Control of its own.
      const refused = await fetch(`${baseUrl}/mcp`, {
        method: 'POST',
        headers: { ...cookie(s.token), 'content-type': 'application/json', accept: 'application/json' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list', params: {} }),
      });
      try {
        expect(refused.status).toBe(406);
        expect(statusAuthTokenCookies(refused)).toHaveLength(1);
        expect(refused.headers.get('Cache-Control'), `status ${refused.status}`).toBe('private');
      } finally {
        await refused.body?.cancel();
      }
    } finally {
      delete process.env.MCP_ALLOWED_HOSTS;
      await new Promise<void>((resolve) => (server ? server.close(() => resolve()) : resolve()));
    }
  });
});
