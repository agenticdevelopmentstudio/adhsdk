"use client";

import { useMemo } from "react";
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

/** The tenant of the CURRENT access token. Features render behind a host auth
 *  gate, so an absent token (null) is a transient non-state, not an error. */
export function useTenantId(): string | null {
  // Token writes re-render the tree via the host AuthProvider; reading at
  // render keeps this hook provider-independent (no toolkit context needed).
  // Read localStorage ONCE per render, then memoise the decode on that token
  // (the previous `[readAccessToken()]` dep re-read storage every render).
  const token = readAccessToken();
  return useMemo(() => tenantIdFromToken(token), [token]);
}
