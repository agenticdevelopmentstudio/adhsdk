"use client";

import { createContext, useContext, useMemo } from "react";
import { jwtClaims, readAccessToken, tokenTenantId } from "@adh-sdk/auth/client";

/** The tenant claims `decodeJwtClaims` has always been typed as returning. Kept as it was
 *  before auth's `jwtClaims` (whose fields are `unknown`) took over the decode, so a consumer
 *  that reads `.ecosystem_id` as a string still compiles. The type is a promise about what the
 *  adh backend mints (string ids), not a runtime check: `tenantIdFromToken` is the reader that
 *  checks. */
interface JwtClaims {
  /** The adh backend mints `ecosystem_id` — the real tenant claim; `tenant_id`
   *  / `project_id` are accepted as fallbacks for a host that mints those. */
  ecosystem_id?: string;
  tenant_id?: string;
  project_id?: string;
}

/** The decoded payload of a three-part JWT, or null. Delegates to auth's server-safe
 *  `jwtClaims`, so the browser and the server decode a token the same way (base64url UTF-8, see
 *  `decodeBase64UrlJson`). */
export function decodeJwtClaims(token: string): JwtClaims | null {
  return jwtClaims(token) as JwtClaims | null;
}

/** The token's tenant: `ecosystem_id` is what the adh backend actually mints; `tenant_id` /
 *  `project_id` are fallbacks for a differently-claimed host (auth's `tokenTenantId`). */
export function tenantIdFromToken(token: string | null): string | null {
  return tokenTenantId(token);
}

/** The session a server render was made for: the tenant and subject of the hub's session cookie,
 *  handed down by `WorkspaceServerSeed`. Never the token. */
export interface SessionHint {
  tenantId: string | null;
  subject: string | null;
}

/** Provided by `WorkspaceServerSeed` around a server-seeded tree; null everywhere else. */
export const SessionHintContext = createContext<SessionHint | null>(null);

/** The tenant of the CURRENT access token. Features render behind a host auth
 *  gate, so an absent token (null) is a transient non-state, not an error.
 *
 *  ON THE SERVER, where storage never holds a token, it falls back to the
 *  {@link SessionHintContext} a server seed provides, so a server render keys its reads under the
 *  same tenant the browser will. IN THE BROWSER the hint is never used: a seed applies there only
 *  when the stored token's subject is the cookie's, so the token's own tenant is the hint's and
 *  both renders match; and once that token is gone (a sign-out) or replaced by another user's,
 *  the hint the seed provided on its first render no longer describes the session, so it must not
 *  key a read. */
export function useTenantId(): string | null {
  // Token writes re-render the tree via the host AuthProvider; reading at
  // render keeps this hook provider-independent (no toolkit context needed).
  // Read localStorage ONCE per render, then memoise the decode on that token
  // (the previous `[readAccessToken()]` dep re-read storage every render).
  const token = readAccessToken();
  const hint = useContext(SessionHintContext);
  const fromToken = useMemo(() => tenantIdFromToken(token), [token]);
  if (token) return fromToken;
  return typeof window === "undefined" ? (hint?.tenantId ?? null) : null;
}
