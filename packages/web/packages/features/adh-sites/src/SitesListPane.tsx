"use client";

// The Sites list in the detail panel: the heading and counts, a table of the active and inactive
// sites with their row actions, the empty state when there are none, and (for a manager) the
// Archived section under it.

import type { ReactNode } from "react";
import {
  Activity,
  Archive,
  Clock,
  Eye,
  ExternalLink,
  ListChecks,
  PanelsTopLeft,
  Pause,
  Play,
  Plus,
  Settings,
  Terminal,
  type LucideIcon,
} from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import {
  useAdhSiteMutations,
  type AdhManagedSite,
  type AdhOwnerSite,
} from "@adh-sdk/data/adh-sites";
import { agoText, LIFESPAN_TONE_CLASS, lifespanText } from "./site-time";
import { SiteStateBadge, SiteVisibilityChip, siteDisplayName, siteTemplateName } from "./site-badges";
import { ArchivedSitesCard } from "./ArchivedSitesCard";
import { useSitesContext } from "./sites-scope";

export interface SitesListPaneProps {
  /** The active and inactive sites: the manager's list for a manager, the visitor list for a member
   *  (a member's rows are `AdhOwnerSite`, with no `schedule`). */
  sites: ReadonlyArray<AdhManagedSite | AdhOwnerSite>;
  /** The archived sites (a manager's `?state=archived` list); empty for a member. */
  archived: readonly AdhManagedSite[];
  /** Open with the Archived section unfolded (the `["archived"]` path). */
  archivedOpen: boolean;
  canManage: boolean;
  /**
   * Opens a row, in place of going to its site view by slug: a member's list can hold one slug
   * twice, once per ecosystem, and the one served elsewhere opens at its own address.
   */
  onOpen?: (site: SiteRowData) => void;
}

type SiteRowData = AdhManagedSite | AdhOwnerSite;

/** Why a member's "New site" and template buttons stay disabled. */
const MANAGERS_ONLY = "Only people who manage this workspace's sites can create one";

/** The templates the empty state offers to start from: each opens the wizard on Name with it chosen. */
const STARTER_TEMPLATES: ReadonlyArray<{ key: string; Icon: LucideIcon }> = [
  { key: "progress", Icon: Activity },
  { key: "checklist", Icon: ListChecks },
  { key: "run-monitor", Icon: Terminal },
  { key: "status-page", Icon: Eye },
];

/** A manager's row: the visitor list's rows carry no `schedule`. */
function isManaged(site: SiteRowData): site is AdhManagedSite {
  return "schedule" in site;
}

function plural(n: number, noun: string): string {
  return `${n} ${noun}${n === 1 ? "" : "s"}`;
}

/** A member's disabled create button, saying why. The title sits on a wrapper because a disabled
 *  button gets no pointer events and so shows no tooltip. */
function ManagersOnly({ children }: { children: ReactNode }) {
  return <span title={MANAGERS_ONLY}>{children}</span>;
}

/** The sites list and its Archived section. */
export function SitesListPane({ sites, archived, archivedOpen, canManage, onOpen }: SitesListPaneProps) {
  const { ecosystemId, siteHandle, navigate, now } = useSitesContext();
  const mutations = useAdhSiteMutations(canManage ? ecosystemId : undefined);
  const { setState } = mutations;
  const busySlug = setState.isPending ? setState.variables?.slug : undefined;

  const active = sites.filter((s) => s.state === "active").length;
  const inactive = sites.filter((s) => s.state === "inactive").length;

  const columns: DataTableColumn<SiteRowData>[] = [
    {
      key: "site",
      header: "Site",
      width: "minmax(10rem, 2fr)",
      render: (site) => (
        <span className="flex min-w-0 flex-col">
          <span className="truncate font-medium text-apt-text">{siteDisplayName(site)}</span>
          <span className="truncate font-mono text-xs text-apt-text-dim">/{site.slug}</span>
        </span>
      ),
    },
    {
      key: "template",
      header: "Template",
      render: (site) => <span className="text-apt-text-muted">{siteTemplateName(site.templateKey)}</span>,
    },
    { key: "state", header: "State", render: (site) => <SiteStateBadge state={site.state} /> },
    {
      key: "visibility",
      header: "Visibility",
      render: (site) => <SiteVisibilityChip visibility={site.visibility} />,
    },
  ];
  if (canManage) {
    // The visitor list carries neither a schedule nor a last-activity time, so a member's table has
    // neither column.
    columns.push(
      {
        key: "lifespan",
        header: "Lifespan",
        render: (site) => {
          if (!isManaged(site)) return null;
          const { text, tone } = lifespanText(site, now);
          return (
            <span className={`inline-flex items-center gap-1 ${LIFESPAN_TONE_CLASS[tone]}`}>
              <Clock className="size-3" aria-hidden />
              {text}
            </span>
          );
        },
      },
      {
        key: "activity",
        header: "Last activity",
        render: (site) => (
          <span className="text-apt-text-muted">{isManaged(site) ? agoText(site.lastActivityAt, now) : "—"}</span>
        ),
      },
    );
  }
  columns.push({
    key: "actions",
    header: "",
    align: "end",
    resizable: false,
    render: (site) => (
      <span className="flex items-center justify-end gap-0.5">
        <RowAction
          label="Open"
          name={siteDisplayName(site)}
          Icon={ExternalLink}
          onClick={() => (onOpen ? onOpen(site) : navigate({ kind: "site", slug: site.slug }))}
        />
        {canManage && (
          <>
            {site.state === "inactive" ? (
              <RowAction
                label="Activate"
                name={siteDisplayName(site)}
                Icon={Play}
                className="text-apt-green"
                disabled={busySlug === site.slug}
                onClick={() => setState.mutate({ slug: site.slug, state: "active" })}
              />
            ) : (
              <RowAction
                label="Deactivate"
                name={siteDisplayName(site)}
                Icon={Pause}
                disabled={busySlug === site.slug}
                onClick={() => setState.mutate({ slug: site.slug, state: "inactive" })}
              />
            )}
            <RowAction
              label="Archive"
              name={siteDisplayName(site)}
              Icon={Archive}
              disabled={busySlug === site.slug}
              onClick={() => setState.mutate({ slug: site.slug, state: "archived" })}
            />
            <RowAction
              label="Settings"
              name={siteDisplayName(site)}
              Icon={Settings}
              onClick={() => navigate({ kind: "settings", slug: site.slug })}
            />
          </>
        )}
      </span>
    ),
  });

  const newSite = (size: "sm" | "default") =>
    canManage ? (
      <Button size={size} onClick={() => navigate({ kind: "new" })}>
        <Plus aria-hidden />
        New site
      </Button>
    ) : (
      <ManagersOnly>
        <Button size={size} disabled aria-label={`New site (${MANAGERS_ONLY})`}>
          <Plus aria-hidden />
          New site
        </Button>
      </ManagersOnly>
    );

  // One error line for the pane's writes, the table's row actions and the Archived card's Activate
  // alike. It sits above the table, or under the empty state when there are no live sites, so a
  // failed Activate from the Archived card still shows.
  const writeError = <ErrorText error={setState.error?.message} className="mb-2" />;

  return (
    <div className="flex flex-col p-6">
      {sites.length === 0 ? (
        <>
          <EmptyState
            icon={<PanelsTopLeft aria-hidden />}
            title={<span className="text-base font-semibold text-apt-text">No sites yet</span>}
            description={
              <>
                A site is a small live page at{" "}
                <code className="rounded bg-apt-surface-2 px-1 font-mono">
                  agenticdeveloperhub.com/{siteHandle ?? "…"}/sites/&lt;name&gt;
                </code>
                . Start one from a template, then push data to it from the{" "}
                <code className="rounded bg-apt-surface-2 px-1 font-mono">adh</code> command line or from a model
                through MCP. It updates as the data arrives.
              </>
            }
            action={
              <div className="flex flex-col items-center gap-3">
                {newSite("default")}
                <p className="text-xs text-apt-text-dim">Or start from a template</p>
                <div className="flex flex-wrap justify-center gap-2">
                  {STARTER_TEMPLATES.map(({ key, Icon }) =>
                    canManage ? (
                      <Button
                        key={key}
                        variant="outline"
                        size="sm"
                        onClick={() => navigate({ kind: "new", templateKey: key })}
                      >
                        <Icon aria-hidden />
                        {siteTemplateName(key)}
                      </Button>
                    ) : (
                      <ManagersOnly key={key}>
                        <Button variant="outline" size="sm" disabled>
                          <Icon aria-hidden />
                          {siteTemplateName(key)}
                        </Button>
                      </ManagersOnly>
                    ),
                  )}
                </div>
              </div>
            }
          />
          {writeError}
        </>
      ) : (
        <>
          <div className="mb-4 flex items-start gap-4">
            <div className="min-w-0 flex-1">
              <h2 className="text-lg font-semibold text-apt-text">Sites</h2>
              <p className="text-sm text-apt-text-muted">
                Small live pages that you or your models publish and feed with data.{" "}
                {plural(sites.length, "site")} · {active} active · {inactive} inactive
              </p>
            </div>
            {newSite("sm")}
          </div>
          {writeError}
          <DataTable<SiteRowData>
            ariaLabel="Sites"
            columns={columns}
            rows={[...sites]}
            // By id: a member's list can hold one slug twice, once per ecosystem.
            getRowId={(site) => site.id}
            autoSizeColumns
          />
        </>
      )}
      {canManage && <ArchivedSitesCard archived={archived} open={archivedOpen} mutations={mutations} />}
    </div>
  );
}

/** One of a row's icon actions: the title names the act, the accessible name names the site too. */
function RowAction({
  label,
  name,
  Icon,
  onClick,
  disabled,
  className,
}: {
  label: string;
  name: string;
  Icon: LucideIcon;
  onClick: () => void;
  disabled?: boolean;
  className?: string;
}) {
  return (
    <Button
      variant="ghost"
      size="icon-sm"
      title={label}
      aria-label={`${label} ${name}`}
      disabled={disabled}
      onClick={onClick}
      className={className}
    >
      <Icon aria-hidden />
    </Button>
  );
}
