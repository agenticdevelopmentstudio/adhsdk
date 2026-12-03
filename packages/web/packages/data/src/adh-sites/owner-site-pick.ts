// Which row of an owner's list an address names. A slug is unique per ECOSYSTEM (adhbackend
// migration 0341), and a workspace's handle lists the sites of every ecosystem the workspace owns,
// so one list can hold the same slug twice.
import type { AdhOwnerSite, AdhSiteAddress } from './wire'

/**
 * The path a site is served at when that is not under `owner`: a list row, or the site the backend
 * answered for `/<owner>/sites/<slug>`. Null when its address names `owner` (both compared
 * lower-case: a handle is matched without regard to case), when it has no address to say
 * otherwise, or when there is no site.
 */
export function pathElsewhere(
  site: { address?: AdhSiteAddress | null } | null | undefined,
  owner: string,
): string | null {
  return site?.address && !sameHandle(site.address.ecosystem, owner) ? site.address.path : null
}

/** Two handles name the same owner: compared lower-case on both sides. */
function sameHandle(a: string, b: string): boolean {
  return a.toLowerCase() === b.toLowerCase()
}

/** True when the row is served under `owner`: its address names it, or it has none to say otherwise. */
function isAt(site: AdhOwnerSite, owner: string): boolean {
  return !site.address || sameHandle(site.address.ecosystem, owner)
}

/** What {@link ownerSiteAt} answers. */
export interface OwnerSiteAt {
  /** The row `/<owner>/sites/<slug>` names; undefined when the list holds no such slug. */
  site: AdhOwnerSite | undefined
  /** The path the site is served at now, when that is not under `owner`; else null. */
  movedTo: string | null
}

/**
 * The row of `sites` (the list read by `owner`) that `/<owner>/sites/<slug>` names. The site
 * served under `owner` itself wins, as it does on the backend; only when `owner` holds no such
 * slug is a site of another ecosystem the answer, with the address it has now in `movedTo`.
 */
export function ownerSiteAt(
  sites: readonly AdhOwnerSite[] | undefined,
  owner: string,
  slug: string,
): OwnerSiteAt {
  const matches = (sites ?? []).filter((s) => s.slug === slug)
  const here = matches.find((s) => isAt(s, owner))
  if (here) return { site: here, movedTo: null }
  const site = matches[0]
  return { site, movedTo: site?.address?.path ?? null }
}

/**
 * `sites` with one row per slug, the one {@link ownerSiteAt} names, in the list's order: what a
 * page that opens its rows by slug below `/<owner>/sites` can show.
 */
export function ownerSitesBySlug(sites: readonly AdhOwnerSite[], owner: string): AdhOwnerSite[] {
  return sites.filter((s) => ownerSiteAt(sites, owner, s.slug).site === s)
}
