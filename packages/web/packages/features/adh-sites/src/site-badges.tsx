"use client";

// The small labels a site carries wherever it is listed or opened: its state, its visibility, its
// template's name, and the name it is shown by. Drawn over @adh-sdk/ui's Badge so every Sites page
// shows them alike.

import { Globe, Network, Pause, Users, type LucideIcon } from "lucide-react";
import { Badge } from "@adh-sdk/ui/components/badge";
import type { AdhSiteState, AdhSiteVisibility } from "@adh-sdk/data/adh-sites";
import { siteTemplates } from "@adh-sdk/site-renderer";

const STATES: Record<AdhSiteState, { label: string; variant: "success" | "orange" | "neutral" }> = {
  active: { label: "Active", variant: "success" },
  inactive: { label: "Inactive", variant: "orange" },
  archived: { label: "Archived", variant: "neutral" },
};

/** A site's state: Active (green), Inactive (orange, with a pause mark) or Archived (muted), with a
 *  dot before the other two. */
export function SiteStateBadge({ state }: { state: AdhSiteState }) {
  const { label, variant } = STATES[state];
  return (
    <Badge variant={variant}>
      {state === "inactive" ? (
        <Pause aria-hidden />
      ) : (
        <span className="size-1.5 rounded-full bg-current" aria-hidden />
      )}
      {label}
    </Badge>
  );
}

const VISIBILITIES: Record<AdhSiteVisibility, { label: string; Icon: LucideIcon }> = {
  ecosystem: { label: "Ecosystem", Icon: Network },
  hub: { label: "Hub", Icon: Users },
  public: { label: "Public", Icon: Globe },
};

/** Who can see a site: Ecosystem, Hub or Public, with its icon. */
export function SiteVisibilityChip({ visibility }: { visibility: AdhSiteVisibility }) {
  const { label, Icon } = VISIBILITIES[visibility];
  return (
    <Badge variant="neutral">
      <Icon aria-hidden />
      {label}
    </Badge>
  );
}

const TEMPLATE_NAMES: ReadonlyMap<string, string> = new Map(siteTemplates.map((t) => [t.key, t.name]));

/** What a site is called on screen: its title, else its slug. */
export function siteDisplayName(site: { title: string; slug: string }): string {
  return site.title || site.slug;
}

/** A site's template, by name: `Run monitor`, `Checklist`; `Custom` when it has none or an unknown one. */
export function siteTemplateName(templateKey: string | null): string {
  return (templateKey && TEMPLATE_NAMES.get(templateKey)) || "Custom";
}
