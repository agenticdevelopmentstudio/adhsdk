"use client";

// A managed site's button bar, under its title row on the Page topic: Deactivate or Activate,
// Extend (a menu, only while active), Open in new tab, and Settings… at the right. Every other
// change to the site is made in Settings.

import { ChevronDown, ExternalLink, Pause, Play, RefreshCw, Settings, X, type LucideIcon } from "lucide-react";
import { ButtonBar } from "@adh-sdk/ui/blocks";
import { Button } from "@adh-sdk/ui/components/button";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuTrigger,
} from "@adh-sdk/ui/components/dropdown-menu";
import type { AdhManagedSite, AdhSiteMutations } from "@adh-sdk/data/adh-sites";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { spanLabel } from "./site-time";
import { useSitesContext } from "./sites-scope";

export interface SiteButtonBarProps {
  site: AdhManagedSite;
  /** The site view's writes: the pane owns them so a failure shows once, under the bar. */
  mutations: AdhSiteMutations;
}

/** One Extend menu row: its icon and label. */
function MenuRow({ Icon, label, onClick }: { Icon: LucideIcon; label: string; onClick: () => void }) {
  return (
    <DropdownMenuItem onClick={onClick}>
      <Icon aria-hidden className="size-3.5" />
      <span>{label}</span>
    </DropdownMenuItem>
  );
}

/** The site's button bar. */
export function SiteButtonBar({ site, mutations }: SiteButtonBarProps) {
  const { navigate, siteHandle } = useSitesContext();
  const origin = usePageOrigin();
  const { setState, update, extend } = mutations;
  const slug = site.slug;
  const active = site.state === "active";
  const span = site.lifespan.inactiveAfterMinutes;
  const busy = setState.isPending || update.isPending || extend.isPending;
  const url = siteAddressUrl(origin, site, siteHandle);

  return (
    // Four labelled actions are wider than a phone: the bar wraps onto a second line rather than
    // run off the window or hide an action behind a menu.
    <ButtonBar ariaLabel="Site actions" className="flex-wrap gap-y-2">
      {active ? (
        <Button
          variant="outline"
          size="sm"
          disabled={busy}
          onClick={() => setState.mutate({ slug, state: "inactive" })}
        >
          <Pause data-icon="inline-start" />
          Deactivate
        </Button>
      ) : (
        <Button
          variant="outline"
          size="sm"
          disabled={busy}
          onClick={() => setState.mutate({ slug, state: "active" })}
        >
          <Play data-icon="inline-start" />
          Activate
        </Button>
      )}
      {active && (
        <DropdownMenu>
          <DropdownMenuTrigger disabled={busy} render={<Button variant="outline" size="sm" />}>
            <RefreshCw data-icon="inline-start" />
            Extend
            <ChevronDown aria-hidden />
          </DropdownMenuTrigger>
          <DropdownMenuContent align="start">
            <MenuRow
              Icon={RefreshCw}
              label={span === null ? "Restart the timer" : `Restart the ${spanLabel(span, { singular: true })} timer`}
              onClick={() => extend.mutate({ slug })}
            />
            {span !== null && (
              <MenuRow
                Icon={X}
                label="Never go inactive"
                onClick={() => update.mutate({ slug, patch: { lifespan: { inactiveAfterMinutes: null } } })}
              />
            )}
          </DropdownMenuContent>
        </DropdownMenu>
      )}
      <Button
        variant="outline"
        size="sm"
        disabled={url === null}
        onClick={() => {
          if (url) window.open(url, "_blank", "noopener");
        }}
      >
        <ExternalLink data-icon="inline-start" />
        Open in new tab
      </Button>
      {/* ml-auto, not a flex-1 spacer: a spacer stays on the first line when the bar wraps, and
          Settings… wrapped alone would start at the left; the margin puts it at the right of
          whichever line it lands on. */}
      <Button
        variant="outline"
        size="sm"
        className="ml-auto"
        onClick={() => navigate({ kind: "settings", slug })}
      >
        <Settings data-icon="inline-start" />
        Settings…
      </Button>
    </ButtonBar>
  );
}
