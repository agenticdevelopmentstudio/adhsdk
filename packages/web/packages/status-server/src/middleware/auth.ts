import { createMiddleware } from 'hono/factory';
import { HTTPException } from 'hono/http-exception';
import type { Context, MiddlewareHandler } from 'hono';
import type { StatusConfig } from '../config/port';
import type { AuthGate, AuthVars, Tier } from '../auth/port';
import { makeResponsePrivate, resetSessionCookie } from '../auth/cookie';

export type { Tier, AuthVars } from '../auth/port';

export function bearer(c: Context): string | undefined {
  const header = c.req.header('Authorization');
  return header?.startsWith('Bearer ') ? header.slice(7).trim() : undefined;
}

/** Thin Hono binding for the host's `AuthGate` (`../auth/port`): resolves the
 *  request through the gate and records {tier, user, token} on the context, or
 *  turns a `null` resolution into the 401 every route downstream expects. All
 *  authentication MECHANISM lives in the gate (the default one is
 *  `../auth/default-adapter`) — this function only translates gate → HTTP.
 *
 *  When the gate reports a signed-in session use (`session`, renewed or not), the
 *  cookie is re-set through `resetSessionCookie` with `config`'s cookie settings and
 *  the Max-Age it chooses (the full lifetime on a renewal, the remaining lifetime
 *  otherwise), so the browser's copy matches the server's `expiresAt` to within a
 *  second. `config` is optional and defaults to `{ cookieSecure: true }`, the safe
 *  setting, so a host's one-argument `requireAuth(gate)` still type-checks;
 *  `createApp` always passes its own config.
 *
 *  A response carrying that re-set cookie is never shared-cacheable: after `next()`
 *  its `Cache-Control` goes through `privateCacheControl` (`private` appended and
 *  `public` dropped unless it already holds `private` or `no-store`), whatever the route declared. `/mcp`, which
 *  writes the raw Node response before this runs, applies the same rule itself. */
export function requireAuth(
  gate: AuthGate,
  config: Pick<StatusConfig, 'cookieSecure'> = { cookieSecure: true },
): MiddlewareHandler<{ Variables: AuthVars }> {
  return createMiddleware<{ Variables: AuthVars }>(async (c, next) => {
    const resolved = await gate.authenticate(c.req);
    if (!resolved) throw new HTTPException(401, { message: 'Unauthorized' });
    if (resolved.session) resetSessionCookie(c, resolved.session, config);
    c.set('tier', resolved.tier);
    c.set('user', resolved.user);
    c.set('token', resolved.token);
    await next();
    if (resolved.session) makeResponsePrivate(c.res);
  });
}

/** Per-route guard for write/config/admin endpoints. Runs AFTER requireAuth. */
export const requireAdmin = createMiddleware<{ Variables: { tier: Tier } }>(async (c, next) => {
  if (c.get('tier') !== 'admin') throw new HTTPException(403, { message: 'Admin required' });
  return next();
});
