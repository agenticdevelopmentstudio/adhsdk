"use client";

// A site's public address, built from the page's own origin so staging shows staging's address:
// the one the backend answered for the site, else the one its ecosystem's handle makes.

import { useSyncExternalStore } from "react";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

/** The page's origin, read on the client only (the server renders no address). */
export function usePageOrigin(): string {
  return useSyncExternalStore(
    noSubscribe,
    () => window.location.origin,
    () => "",
  );
}
function noSubscribe(): () => void {
  return () => {};
}

/**
 * The site's address: the one the backend answered, else the one its ecosystem's handle makes,
 * else null (the backend named none and the handle is not read yet, or its read failed).
 */
export function siteAddressUrl(
  origin: string,
  // A member's list row may carry no address at all; a managed site carries one or null.
  site: { slug: string; address?: AdhManagedSite["address"] },
  siteHandle: string | undefined,
): string | null {
  if (site.address?.path) return `${origin}${site.address.path}`;
  return siteHandle ? `${origin}/${siteHandle}/sites/${site.slug}` : null;
}

/**
 * What the URL field shows before its editable last part: the page origin with its scheme kept,
 * then the handle (`…` until it is known), then `/sites/`. So a https page shows
 * `https://<host>/<handle>/sites/`.
 */
export function siteUrlPrefix(origin: string, siteHandle: string | undefined): string {
  return `${origin}/${siteHandle ?? "…"}/sites/`;
}

/** The origin's host (and port), its scheme dropped: the empty state's example address. */
export function pageHost(origin: string): string {
  return origin.replace(/^[a-z][a-z\d+.-]*:\/\//i, "");
}
