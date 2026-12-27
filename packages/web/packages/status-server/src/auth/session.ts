import type { AuthStore, AuthUser } from '../storage/ports';
import { sessionRenewalDue } from '../storage/ports';

/** A session cookie resolved to its user, and whether this use renewed it. */
export interface UserSession {
  user: AuthUser;
  /** True when this use slid the session forward: the caller re-sets the cookie. */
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
  return { user: live.user, renewed };
}
