"use client";

// A managed site's summary line, under its button bar: its state, visibility, lifespan, template,
// last data and address, as facts. None of them is a control; each is changed in Settings. The
// address is a live link to the public site, opening in a new tab, with "Copy address" beside it.

import { Clock } from "lucide-react";
import { CopyableLink } from "@adh-sdk/ui/components/copyable-link";
import { cn } from "@adh-sdk/ui/lib/utils";
import type { AdhManagedSite, AdhSiteVisibility } from "@adh-sdk/data/adh-sites";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { SiteStateBadge, siteTemplateName } from "./site-badges";
import { agoText, LIFESPAN_TONE_CLASS, summaryLifespanText } from "./site-time";
import { useSitesContext } from "./sites-scope";

export interface SiteSummaryLineProps {
  site: AdhManagedSite;
}

const VISIBILITY_LABEL: Record<AdhSiteVisibility, string> = {
  ecosystem: "Ecosystem",
  hub: "Hub",
  public: "Public",
};

/** The summary line. */
export function SiteSummaryLine({ site }: SiteSummaryLineProps) {
  const { now, siteHandle } = useSitesContext();
  const origin = usePageOrigin();
  const lifespan = summaryLifespanText(site, now);
  const url = siteAddressUrl(origin, site, siteHandle);

  return (
    <div
      role="group"
      aria-label="Summary"
      className="flex flex-wrap items-center gap-x-3.5 gap-y-1.5 border-b border-apt-border pb-3 text-xs text-apt-text-muted"
    >
      <SiteStateBadge state={site.state} />
      <span>{VISIBILITY_LABEL[site.visibility]}</span>
      <span className={cn("inline-flex items-center gap-1", LIFESPAN_TONE_CLASS[lifespan.tone])}>
        <Clock aria-hidden className="size-3" />
        {lifespan.text}
      </span>
      <span>{siteTemplateName(site.templateKey)}</span>
      <span>{site.lastActivityAt === null ? "No data yet" : `Last data ${agoText(site.lastActivityAt, now)}`}</span>
      {/* The full address, scheme included, as a link; `…/sites/<slug>` as plain text while no
          address can be built yet, so nothing half-built is offered to open or copy. */}
      {url !== null ? (
        <CopyableLink url={url} className="ml-auto" />
      ) : (
        <span className="ml-auto min-w-0 truncate text-apt-text-dim">{`…/sites/${site.slug}`}</span>
      )}
    </div>
  );
}
