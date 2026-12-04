"use client";

// The notice over an inactive site: what being inactive means. Nothing for any other state, and
// no button: Activate is in the site's button bar.

import { Callout } from "@adh-sdk/ui/components/callout";
import type { AdhManagedSite } from "@adh-sdk/data/adh-sites";

export interface SiteStateBannerProps {
  site: Pick<AdhManagedSite, "state">;
}

export const INACTIVE_NOTICE =
  'This site is inactive. Visitors see "not available" and data pushes are refused until it is activated.';

/** The inactive notice, or nothing. */
export function SiteStateBanner({ site }: SiteStateBannerProps) {
  if (site.state !== "inactive") return null;
  return <Callout tone="warning">{INACTIVE_NOTICE}</Callout>;
}
