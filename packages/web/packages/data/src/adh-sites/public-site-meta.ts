// @adh-sdk/data/adh-sites/server: a site's metadata, read on the SERVER for a public site page's
// `generateMetadata` (ADH Sites phase 10).
//
// SERVER ONLY, by convention, as `@adh-sdk/adh/profile-server` is (this workspace does not install
// the `server-only` package). It is its own entry, published as `./adh-sites/server` and
// deliberately absent from the `./adh-sites` barrel, so a client component cannot reach it through
// the normal import. It imports nothing but types, so its bundle carries no 'use client' module.
//
// ALWAYS ANONYMOUS. It calls the backend's anonymous twin `/public/sites/<owner>/<slug>` with no
// Authorization header: a server component in this fleet holds no viewer identity, and that is
// what keeps the response cacheable and safe to share. A site that is not public reads as null
// here even for a visitor who may see it; the page body reads it in the browser.

import type { AdhSiteAddress, AdhSiteRecord } from './wire'

/** What a page's metadata needs of a site. */
export type AdhPublicSiteMeta = Pick<
  AdhSiteRecord,
  'title' | 'description' | 'visibility' | 'state'
> & {
  /**
   * The site's address now, `/<ecosystem>/sites/<site>`. When it is not the path that was asked
   * for (an old workspace address, or a handle the ecosystem gave up), the page redirects to it
   * with a temporary redirect (307: an ecosystem can give a handle up and another take it, so a
   * browser must not keep the redirect) and names it as the canonical URL. Null from a backend older than migration 0341.
   */
  address: AdhSiteAddress | null
  /**
   * The handle of the workspace the site belongs to, for naming who publishes it. It is not the
   * handle the site was asked for by when that names an ecosystem. Null when the backend names
   * no handle.
   */
  owner: string | null
}

/**
 * A site's title, description, visibility, state and address, as an anonymous visitor reads them (adhbackend
 * `openapi/paths/sites.ts`, `GET /public/sites/{owner}/{site}`: `{ site: VisitorSite }`).
 *
 * Answers null on a 404: no such site, or none this request may see (the backend does not tell the
 * two apart). Any other failure THROWS, as `fetchPublicPrincipal` does, so "we could not ask" stays
 * distinguishable from "there is nothing there"; so does a missing `API_BACKEND_URL`. The caller
 * decides what a throw means for its page.
 */
export async function fetchPublicSiteMeta(
  owner: string,
  slug: string,
): Promise<AdhPublicSiteMeta | null> {
  // Read exactly as `@adh-sdk/adh/profile-server` reads it: trim, then strip a trailing slash,
  // so `API_BACKEND_URL=https://x/` does not double the slash before `public/...`.
  const backend = process.env.API_BACKEND_URL?.trim().replace(/\/+$/, '')
  if (!backend) {
    throw new Error(
      'API_BACKEND_URL is not set. Configure it in each Vercel project (and .env.local for ' +
        'local dev, e.g. http://localhost:8080).',
    )
  }
  const res = await fetch(
    `${backend}/public/sites/${encodeURIComponent(owner)}/${encodeURIComponent(slug)}`,
    // `next` is Next's extension of RequestInit; the cast keeps this package free of Next's types.
    { next: { revalidate: 30 } } as RequestInit,
  )
  if (res.status === 404) return null
  if (!res.ok) throw new Error(`Failed to fetch site: ${res.status}`)
  const { site } = (await res.json()) as { site: AdhSiteRecord }
  return {
    title: site.title,
    description: site.description ?? null,
    visibility: site.visibility,
    state: site.state,
    address: site.address ?? null,
    owner: site.owner && 'handle' in site.owner ? site.owner.handle : null,
  }
}
