// No directive and no imports, on purpose: the site token is read by the browser entries (the
// flags, the themes and the server bags, through `@adh-sdk/auth/client`) and by a server
// component's signed-out fetch (through `@adh-sdk/auth/server`). A `"use client"` module cannot
// be called from a server component, so the helpers the two sides share live in a module that is
// neither, as `jwt-claims.ts` does.

/**
 * The header a site's token rides in on a signed-out read of the token-gated routes (the flags,
 * the server bags, the AI catalog, the shared themes). adhbackend's `requireReadToken` reads it
 * only when no valid bearer is present, so it is for signed-out reads: a signed-in read sends the
 * user's bearer instead, never this in its place.
 */
export const SITE_TOKEN_HEADER = 'X-ADH-Site-Token'

/**
 * `init` with the site's token in {@link SITE_TOKEN_HEADER}, for a `publicJson` /
 * `listAllPublicV1` read or a server component's own signed-out `fetch`. The token is the one
 * the site configures (never a constant in the toolkit); an empty or blank token throws rather
 * than sending an empty header, so a caller with no token decides what that means before it asks.
 */
export function withSiteToken(init: RequestInit, siteToken: string): RequestInit {
  const token = siteToken.trim()
  if (token === '') throw new Error('withSiteToken: the site token is empty')
  const headers = new Headers(init.headers)
  headers.set(SITE_TOKEN_HEADER, token)
  return { ...init, headers }
}

/** The site's token from its environment, `NEXT_PUBLIC_ADH_SITE_TOKEN`: the one configuration
 *  entry per site, read where Next inlines `NEXT_PUBLIC_*` at build. Blank reads as unset. */
export function siteTokenFromEnv(): string | undefined {
  const token = process.env.NEXT_PUBLIC_ADH_SITE_TOKEN?.trim()
  return token ? token : undefined
}
