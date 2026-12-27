import type { AuthStore, AuthUser } from '../storage/ports';
import { SESSION_TTL_MS, sessionRenewalDue } from '../storage/ports';

/** A session cookie resolved to its user, its expiry after this use, and whether
 *  this use renewed it. */
export interface UserSession {
  user: AuthUser;
  /** When the session expires after this use: 30 days from now when it renewed,
   *  otherwise the stored `expires_at`. The cookie's Max-Age is taken from it. */
  expiresAt: Date;
  /** True when this use slid the session forward (wrote the sessions table). */
  renewed: boolean;
}

/** Whether a user holds a signed-in role (dashboard access). `pending` does not. */
export function isSignedIn(user: AuthUser): boolean {
  return user.role === 'admin' || user.role === 'viewer';
}

/** Resolve a session cookie token, renewing it (the sliding session) when its user is
 *  signed in and it has less than `SESSION_RENEW_BELOW_MS` left. The ONE place the
 *  renewal rule is applied: the default `AuthGate` and `GET /auth/me` both call it.
 *  An unknown or expired token resolves to null (the store reaps an expired row). */
export async function resolveUserSession(auth: AuthStore, token: string | undefined): Promise<UserSession | null> {
  const live = await auth.resolveLiveSession(token);
  if (!live || !token) return null;
  const renewed = isSignedIn(live.user) && sessionRenewalDue(live.expiresAt) && (await auth.renewSession(token));
  // After a renewal the store set expires_at to now + SESSION_TTL_MS. A renewal lost
  // to a concurrent request keeps the expiry read here: never later than the server's.
  const expiresAt = renewed ? new Date(Date.now() + SESSION_TTL_MS) : live.expiresAt;
  return { user: live.user, expiresAt, renewed };
}
