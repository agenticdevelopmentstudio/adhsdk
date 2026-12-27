import type { AuthStore, AuthUser } from '../storage/ports';
import { sessionRenewalDue } from '../storage/ports';
import type { SessionUse } from './port';

/** A session cookie resolved to its user and the signed-in session use it is (if any). */
export interface UserSession {
  user: AuthUser;
  /** The signed-in session use whose cookie is re-set (`resetSessionCookie`): the
   *  token, the session's stored expiry after this use (the `expires_at` a renewal
   *  wrote, this use's or a concurrent one's, otherwise the unchanged one) and
   *  `renewed`, true only when this use slid the session forward (wrote the table). Null for a user who is not signed
   *  in (`pending`), whose session renews nothing and sets no cookie. */
  signedIn: Required<SessionUse> | null;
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
  if (!isSignedIn(live.user)) return { user: live.user, signedIn: null };
  if (!sessionRenewalDue(live.expiresAt)) {
    return { user: live.user, signedIn: { token, expiresAt: live.expiresAt, renewed: false } };
  }
  // A due session reports the expires_at the store holds after the renewal, whether
  // this request wrote it or a concurrent one did: never the stale expiry read above.
  // A session gone before the renewal (revoked, expired) resolves to null.
  const renewal = await auth.renewSession(token);
  if (!renewal) return null;
  return { user: live.user, signedIn: { token, ...renewal } };
}
