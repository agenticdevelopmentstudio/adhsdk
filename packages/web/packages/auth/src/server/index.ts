// Server-safe: nothing reachable from this entry carries `"use client"`, so a server component
// or a route handler can call every export.
export { makeProxyHandlers, proxyToBackend, resolveBackendUrl } from './proxy'
// Unverified claim reads (the same module the client entry re-exports).
export {
  decodeBase64UrlJson,
  jwtClaims,
  tokenSubject,
  tokenTenantId,
  tokenExpiresAtMs,
  type JwtClaims,
} from '../jwt-claims'
