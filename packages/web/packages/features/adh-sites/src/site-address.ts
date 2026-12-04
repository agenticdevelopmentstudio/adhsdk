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
  site: Pick<AdhManagedSite, "slug" | "address">,
  siteHandle: string | undefined,
): string | null {
  if (site.address?.path) return `${origin}${site.address.path}`;
  return siteHandle ? `${origin}/${siteHandle}/sites/${site.slug}` : null;
}
