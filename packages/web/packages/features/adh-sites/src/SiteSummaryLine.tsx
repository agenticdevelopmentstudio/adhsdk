"use client";

// A managed site's summary line, under its button bar: its state, visibility, lifespan, template,
// last data and address, as facts. None of them is a control; each is changed in Settings. The
// address carries the one control, "Copy address".

import { Clock } from "lucide-react";
import { CopyButton } from "@adh-sdk/ui/components/copy-button";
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

/**
 * The address as the summary line names it: the one "Copy address" copies, without its scheme, so
 * staging names staging's host; `…/sites/<slug>` while no address can be built yet.
 */
function addressText(url: string | null, slug: string): string {
  return url === null ? `…/sites/${slug}` : url.replace(/^[a-z][a-z\d+.-]*:\/\//i, "");
}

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
      <span className="ml-auto inline-flex min-w-0 items-center gap-1.5 text-apt-text-dim">
        <span className="min-w-0 truncate">{addressText(url, site.slug)}</span>
        {url !== null && <CopyButton label="Copy address" getText={() => url} />}
      </span>
    </div>
  );
}
