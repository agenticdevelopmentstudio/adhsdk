import type { AuthStore, AuthUser } from '../storage/ports';
import { sessionRenewalDue } from '../storage/ports';
import type { SessionUse } from './port';

/** A session cookie resolved to its user, the signed-in session use it is (if any),
 *  and whether this use renewed it. */
export interface UserSession {
  user: AuthUser;
  /** The signed-in session use whose cookie is re-set (`resetSessionCookie`): the
   *  token and the session's expiry after this use (the `expires_at` the renewal wrote
   *  when it renewed, otherwise the stored one). Null for a user who is not signed in
   *  (`pending`), whose session renews nothing and sets no cookie. */
  signedIn: SessionUse | null;
  /** True when this use slid the session forward (wrote the sessions table). */
  renewed: boolean;
}

/** Whether a user holds a signed-in role (dashboard access). `pending` does not. */
export function isSignedIn(user: AuthUser): boolean {
  return user.role === 'admin' || user.role === 'viewer';
}

/** Resolve a session cookie token, renewing it (the sliding session) when its user is
 *  signed in and it has less than `SESSION_RENEW_BELOW_MS` left. The ONE place the
 *  signed-in rule and the renewal are applied: the default `AuthGate` reports
 *  `signedIn` as its resolution's `session`, and `GET /auth/me` re-sets the cookie from
 *  it; neither re-checks the role or the token.
 *  An unknown or expired token resolves to null (the store reaps an expired row). */
export async function resolveUserSession(auth: AuthStore, token: string | undefined): Promise<UserSession | null> {
  const live = await auth.resolveLiveSession(token);
  if (!live || !token) return null;
  if (!isSignedIn(live.user)) return { user: live.user, signedIn: null, renewed: false };
  // A renewal reports the expires_at the store wrote. A renewal lost to a concurrent
  // request keeps the expiry read here: never later than the server's.
  const renewedTo = sessionRenewalDue(live.expiresAt) ? await auth.renewSession(token) : null;
  return {
    user: live.user,
    signedIn: { token, expiresAt: renewedTo ?? live.expiresAt },
    renewed: renewedTo !== null,
  };
}
