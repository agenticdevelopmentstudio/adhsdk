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
// The site token a signed-out read carries (the same module the client entry re-exports), for a
// server component's fetch of a token-gated route.
export { SITE_TOKEN_HEADER, withSiteToken, siteTokenFromEnv } from '../site-token'
// The hub's session cookie: a copy of the access token for the hub's own server, never a
// credential to the backend.
export {
  HUB_SESSION_COOKIE_SECURE,
  HUB_SESSION_COOKIE_LOCAL,
  HUB_SESSION_COOKIE_SKEW_S,
  HUB_SESSION_COOKIE_ATTRS,
  HUB_SESSION_OUTCOME_HEADER,
  hubSessionCookieName,
  hubSessionCookie,
  readHubSessionCookie,
  type HubSessionCookie,
  type HubSessionOutcome,
  type HubSession,
  type CookieJarLike,
} from './session-cookie'
