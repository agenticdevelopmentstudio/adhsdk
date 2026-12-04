"use client";

import { createContext, useContext, useMemo } from "react";
import { jwtClaims, readAccessToken, tokenTenantId, type JwtClaims } from "@adh-sdk/auth/client";

/** The decoded payload of a three-part JWT, or null. Delegates to auth's server-safe
 *  `jwtClaims`, so the browser and the server decode a token the same way (base64url UTF-8, see
 *  `decodeBase64UrlJson`). */
export function decodeJwtClaims(token: string): JwtClaims | null {
  return jwtClaims(token);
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
 *  With no token in storage — always the case on the server — it falls back to the
 *  {@link SessionHintContext} a server seed provides, so a server render keys its reads under the
 *  same tenant the browser will. In the browser the seed applies only when the stored token's
 *  subject is the cookie's, so the token's tenant and the hint agree and both renders match. */
export function useTenantId(): string | null {
  // Token writes re-render the tree via the host AuthProvider; reading at
  // render keeps this hook provider-independent (no toolkit context needed).
  // Read localStorage ONCE per render, then memoise the decode on that token
  // (the previous `[readAccessToken()]` dep re-read storage every render).
  const token = readAccessToken();
  const hint = useContext(SessionHintContext);
  const fromToken = useMemo(() => tenantIdFromToken(token), [token]);
  return token ? fromToken : (hint?.tenantId ?? null);
}
