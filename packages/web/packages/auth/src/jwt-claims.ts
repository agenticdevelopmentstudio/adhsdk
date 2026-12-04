// No directive and no imports, on purpose: this module is shared by the browser entries
// (`tokens.ts`, `@adh-sdk/data`'s tenant) and the server entry (`@adh-sdk/auth/server`, read by
// a server component to decode the hub's session cookie). A `"use client"` module cannot be
// called from a server component, so the decode the two sides share has to live in a module
// that is neither.
//
// Everything here parses claims WITHOUT verifying the signature. The answers are hints: cache
// scoping, when to refresh, how long a cookie copy may live. Never authorization: the backend
// verifies every token it is sent.

/**
 * Decode a base64url-encoded JSON segment — a JWT payload, or the claims half of the
 * self-describing state token the backend mints for an OAuth round-trip. Returns null for
 * anything that is not decodable JSON, which is the one answer every caller has a screen for.
 *
 * THE UTF-8 STEP IS THE WHOLE POINT. `atob` yields a binary string with one code unit per
 * BYTE, so `JSON.parse(atob(...))` reads every multi-byte character as its separate bytes: a
 * name, a workspace slug or a provider label with an accent in it comes back mojibake, and a
 * byte pair that happens to land on a quote or a backslash makes the parse throw outright —
 * which each caller then reports as a malformed token, i.e. as a sign-out or an
 * expired-link screen for a token that was perfectly valid. Decoding the bytes as UTF-8
 * first is the fix, and `fatal: true` refuses an invalid sequence rather than substituting
 * U+FFFD: these segments are covered by a signature computed over the original bytes, so a
 * claim silently rewritten to replacement characters is a value nothing ever signed.
 *
 * It lives in `@adh-sdk/auth`, the package with no `@adh-sdk` dependency of its own, because
 * three copies of this decode existed in two packages and all three had the same bug — the
 * shape of a defect that is fixed once and returns in the copies nobody grepped for.
 */
export function decodeBase64UrlJson(segment: string): unknown {
  try {
    const b64 = segment.replace(/-/g, '+').replace(/_/g, '/')
    const padded = b64 + '='.repeat((4 - (b64.length % 4)) % 4)
    const bytes = Uint8Array.from(atob(padded), (ch) => ch.charCodeAt(0))
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes)) as unknown
  } catch {
    return null
  }
}

/** The claims this toolkit reads from an access token. Any of them may be absent, and none is
 *  trusted to have the type it should: the readers below check. */
export interface JwtClaims {
  /** The signed-in principal. */
  sub?: unknown
  /** Expiry, in seconds since the epoch. */
  exp?: unknown
  /** The adh backend mints `ecosystem_id` — the real tenant claim; `tenant_id` /
   *  `project_id` are accepted as fallbacks for a host that mints those. */
  ecosystem_id?: unknown
  tenant_id?: unknown
  project_id?: unknown
  [claim: string]: unknown
}

/** The decoded payload of a three-part JWT, or null when `token` is absent, is not three
 *  dot-separated parts, or its payload is not a JSON object. */
export function jwtClaims(token: string | null | undefined): JwtClaims | null {
  if (!token) return null
  const parts = token.split('.')
  const body = parts[1]
  if (parts.length !== 3 || !body) return null
  const claims = decodeBase64UrlJson(body)
  if (!claims || typeof claims !== 'object' || Array.isArray(claims)) return null
  return claims as JwtClaims
}

function stringClaim(value: unknown): string | null {
  return typeof value === 'string' && value !== '' ? value : null
}

/** The token's `sub` claim, or null. */
export function tokenSubject(token: string | null | undefined): string | null {
  return stringClaim(jwtClaims(token)?.sub)
}

/** The token's tenant: `ecosystem_id` (what the adh backend actually mints), then `tenant_id`,
 *  then `project_id` (fallbacks for a differently-claimed host), or null. Reading the wrong
 *  claim first once made this null for every real token (a no-op scope guard). */
export function tokenTenantId(token: string | null | undefined): string | null {
  const claims = jwtClaims(token)
  if (!claims) return null
  return stringClaim(claims.ecosystem_id) ?? stringClaim(claims.tenant_id) ?? stringClaim(claims.project_id)
}

/** The token's `exp` claim in milliseconds since the epoch, or null when it has no numeric
 *  `exp` (not a JWT, malformed, or no expiry). */
export function tokenExpiresAtMs(token: string | null | undefined): number | null {
  const exp = jwtClaims(token)?.exp
  return typeof exp === 'number' && Number.isFinite(exp) ? exp * 1000 : null
}
