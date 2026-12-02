"use client";

// A managed site's controls in the detail header, right of its title: the state control, the
// visibility chip, the lifespan text with Extend, Edit layout, and the settings gear. Only a
// manager's site view draws this strip, so every control here is a manager's.

import {
  Archive,
  Check,
  ChevronDown,
  Clock,
  Globe,
  LayoutTemplate,
  Network,
  Pause,
  Play,
  RefreshCw,
  Settings,
  Users,
  X,
  type LucideIcon,
} from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@adh-sdk/ui/components/button";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@adh-sdk/ui/components/dropdown-menu";
import { Separator } from "@adh-sdk/ui/components/separator";
import { cn } from "@adh-sdk/ui/lib/utils";
import {
  useSitesSettings,
  type AdhManagedSite,
  type AdhSiteMutations,
  type AdhSiteState,
  type AdhSiteVisibility,
} from "@adh-sdk/data/adh-sites";
import { LIFESPAN_TONE_CLASS, lifespanText, spanLabel } from "./site-time";
import { SiteVisibilityChip } from "./site-badges";
import { useSitesContext } from "./sites-scope";

export interface SiteHeaderControlsProps {
  site: AdhManagedSite;
  /** The site view's writes: the pane owns them so a failed call shows under the header, where
   *  this strip (portalled into the header) cannot draw it. */
  mutations: AdhSiteMutations;
  className?: string;
}

const STATE_LABEL: Record<AdhSiteState, string> = {
  active: "Active",
  inactive: "Inactive",
  archived: "Archived",
};

/** The state control's face: green while active, warn while inactive, muted when archived. */
const STATE_TONE: Record<AdhSiteState, string> = {
  active: "bg-apt-green/15 text-apt-green hover:bg-apt-green/25",
  inactive: "bg-apt-orange/15 text-apt-orange hover:bg-apt-orange/25",
  archived: "text-apt-text-muted",
};

const VISIBILITY_ITEMS: ReadonlyArray<{ value: AdhSiteVisibility; label: string; hint: string; Icon: LucideIcon }> = [
  { value: "ecosystem", label: "Ecosystem", hint: "ecosystem members", Icon: Network },
  { value: "hub", label: "Hub", hint: "anyone signed in", Icon: Users },
  { value: "public", label: "Public", hint: "anyone", Icon: Globe },
];

/** One menu row: its icon (a check when it is the current choice), its label and a dim hint. */
function MenuRow({
  Icon,
  current,
  label,
  hint,
  danger,
  onClick,
}: {
  Icon: LucideIcon;
  current?: boolean;
  label: string;
  hint?: ReactNode;
  danger?: boolean;
  onClick: () => void;
}) {
  const Shown = current ? Check : Icon;
  return (
    <DropdownMenuItem onClick={onClick} className={cn(danger && "text-apt-red")}>
      <Shown aria-hidden className="size-3.5" />
      <span>{label}</span>
      {hint ? <small className="ml-auto pl-4 text-xs text-apt-text-dim">{hint}</small> : null}
    </DropdownMenuItem>
  );
}

/** The managed site's header controls. */
export function SiteHeaderControls({ site, mutations, className }: SiteHeaderControlsProps) {
  const { ecosystemId, navigate, now } = useSitesContext();
  const settings = useSitesSettings(ecosystemId);
  const { setState, update, extend } = mutations;
  const slug = site.slug;

  const deleteDays = settings.data?.archivedDeleteAfterDays;
  const archiveHint =
    deleteDays === undefined ? "deleted later" : `deleted after ${deleteDays} ${deleteDays === 1 ? "day" : "days"}`;

  const chooseState = (state: AdhSiteState) => {
    if (state === site.state) return;
    setState.mutate(
      { slug, state },
      state === "archived" ? { onSuccess: () => navigate({ kind: "list" }) } : undefined,
    );
  };
  const chooseVisibility = (visibility: AdhSiteVisibility) => {
    if (visibility === site.visibility) return;
    update.mutate({ slug, patch: { visibility } });
  };

  const { text: lifespan, tone } = lifespanText(site, now);
  const span = site.lifespan.inactiveAfterMinutes;
  const busy = setState.isPending || update.isPending || extend.isPending;

  return (
    <span className={cn("flex shrink-0 items-center gap-2 font-sans text-xs tracking-normal", className)}>
      <DropdownMenu>
        <DropdownMenuTrigger
          disabled={busy}
          render={
            <Button
              variant="outline"
              size="xs"
              aria-label={`State: ${STATE_LABEL[site.state]}`}
              className={STATE_TONE[site.state]}
            />
          }
        >
          {site.state !== "inactive" && <span className="size-1.5 rounded-full bg-current" aria-hidden />}
          {STATE_LABEL[site.state]}
          <ChevronDown aria-hidden />
        </DropdownMenuTrigger>
        <DropdownMenuContent align="end">
          <MenuRow
            Icon={Play}
            current={site.state === "active"}
            label="Active"
            hint="accepts data"
            onClick={() => chooseState("active")}
          />
          <MenuRow
            Icon={Pause}
            current={site.state === "inactive"}
            label="Inactive"
            hint="refuses data pushes"
            onClick={() => chooseState("inactive")}
          />
          <DropdownMenuSeparator />
          <MenuRow
            Icon={Archive}
            current={site.state === "archived"}
            label="Archive"
            hint={archiveHint}
            danger
            onClick={() => chooseState("archived")}
          />
        </DropdownMenuContent>
      </DropdownMenu>

      <DropdownMenu>
        <DropdownMenuTrigger
          disabled={busy}
          render={
            <button
              type="button"
              aria-label={`Visibility: ${VISIBILITY_ITEMS.find((v) => v.value === site.visibility)?.label}`}
              className="rounded-full outline-none focus-visible:ring-2 focus-visible:ring-apt-gold/40 disabled:opacity-50"
            />
          }
        >
          <SiteVisibilityChip visibility={site.visibility} />
        </DropdownMenuTrigger>
        <DropdownMenuContent align="end">
          {VISIBILITY_ITEMS.map(({ value, label, hint, Icon }) => (
            <MenuRow
              key={value}
              Icon={Icon}
              current={site.visibility === value}
              label={label}
              hint={hint}
              onClick={() => chooseVisibility(value)}
            />
          ))}
        </DropdownMenuContent>
      </DropdownMenu>

      <span className={cn("inline-flex items-center gap-1 whitespace-nowrap", LIFESPAN_TONE_CLASS[tone])}>
        <Clock className="size-3" aria-hidden />
        {lifespan}
      </span>

      {site.state === "active" && (
        <DropdownMenu>
          <DropdownMenuTrigger disabled={busy} render={<Button variant="outline" size="xs" />}>
            <RefreshCw aria-hidden />
            Extend
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end">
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

      <Separator orientation="vertical" className="h-4" />
      <Button variant="ghost" size="xs" title="Edit layout" onClick={() => navigate({ kind: "layout", slug })}>
        <LayoutTemplate aria-hidden />
        Edit layout
      </Button>
      <Button
        variant="ghost"
        size="icon-sm"
        title="Site settings"
        aria-label="Site settings"
        onClick={() => navigate({ kind: "settings", slug })}
      >
        <Settings aria-hidden />
      </Button>
      <Separator orientation="vertical" className="h-4" />
    </span>
  );
}
