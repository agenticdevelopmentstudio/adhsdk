"use client";

// The banner over an inactive or archived site: what the state means, when the sweep acts next,
// and Activate. Nothing for an active site.

import { Play } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { Callout } from "@adh-sdk/ui/components/callout";
import type { AdhManagedSite, AdhSiteMutations } from "@adh-sdk/data/adh-sites";
import { untilText } from "./site-time";
import { useSitesContext } from "./sites-scope";

export interface SiteStateBannerProps {
  site: AdhManagedSite;
  /** The site view's writes, shared with its header so a failure shows in one place. */
  mutations: AdhSiteMutations;
}

/** The banner's sentence for a site's state, or null for an active site. */
function bannerText(site: AdhManagedSite, now: number): string | null {
  if (site.state === "inactive") {
    const { archivesAt } = site.schedule;
    return `This site is inactive. Data pushes are refused.${
      archivesAt ? ` It will be archived in ${untilText(archivesAt, now)}.` : ""
    }`;
  }
  if (site.state === "archived") {
    const { deletesAt } = site.schedule;
    return `This site is archived.${deletesAt ? ` It will be deleted in ${untilText(deletesAt, now)}.` : ""}`;
  }
  return null;
}

/** The inactive or archived banner, with Activate. */
export function SiteStateBanner({ site, mutations }: SiteStateBannerProps) {
  const { now } = useSitesContext();
  const text = bannerText(site, now);
  if (!text) return null;
  const { setState } = mutations;
  return (
    <Callout tone="warning">
      <div className="flex items-center gap-3">
        <span className="min-w-0 flex-1">{text}</span>
        <Button
          size="sm"
          disabled={setState.isPending}
          onClick={() => setState.mutate({ slug: site.slug, state: "active" })}
        >
          <Play aria-hidden />
          Activate
        </Button>
      </div>
    </Callout>
  );
}
