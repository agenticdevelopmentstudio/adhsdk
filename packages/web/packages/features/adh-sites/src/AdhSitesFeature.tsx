"use client";

// The Sites feature's entry: it resolves whose sites to show, publishes the "Sites" rail level, and
// renders the pane the path names. Under the hub's rail host the level merges into the shell's one
// stack; with no host, RailHostBoundary renders the stack itself (as ResourceExplorer does).

import { useMemo, type ReactElement } from "react";
import { Archive, Plus } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import type { TopicDetailItem, TopicLevel } from "@adh-sdk/ui/blocks";
import { RailHostBoundary, StackLevels } from "@adh-sdk/resource";
import {
  isSitesFeatureOff,
  useManagedSites,
  useOwnerSites,
  type AdhManagedSite,
  type AdhOwnerSite,
  type AdhSiteState,
} from "@adh-sdk/data/adh-sites";
import { siteTemplates } from "@adh-sdk/site-renderer";
import { parseSitesPath, sitesPathOf, type SitesView } from "./sites-path";
import { SitesScopeProvider, useSitesScope } from "./sites-scope";
import { SitesListPane } from "./SitesListPane";
import { SiteViewPane } from "./SiteViewPane";
import { SiteSettingsPane } from "./SiteSettingsPane";

export interface AdhSitesFeatureProps {
  /** The workspace whose sites to show; also the visitor routes' owner handle. */
  workspaceSlug: string;
  /** The path segments below `/<workspace>/sites`. */
  path: readonly string[];
  /** Go to new segments below `/<workspace>/sites`. */
  navigate: (segments: string[]) => void;
}

/** The rail row that opens the list with Archived unfolded. `@` is never in a slug, so this id
 *  cannot collide with a site's row. */
const ARCHIVED_ROW_ID = "@archived";

const COMING_SOON = "Coming in the next release";

const TEMPLATE_NAMES: ReadonlyMap<string, string> = new Map(siteTemplates.map((t) => [t.key, t.name]));

function templateName(templateKey: string | null): string {
  return (templateKey && TEMPLATE_NAMES.get(templateKey)) || "Custom";
}

function errorText(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}

/** The state dot in a rail row's icon slot: green for active, orange for inactive. */
function StateDot({ state }: { state: AdhSiteState }) {
  return (
    <span className="flex size-4 items-center justify-center" aria-hidden>
      <span
        className={
          state === "active"
            ? "size-2 rounded-full bg-apt-green"
            : state === "inactive"
              ? "size-2 rounded-full bg-apt-orange"
              : "size-2 rounded-full bg-apt-text-dim"
        }
      />
    </span>
  );
}

/** The level's "New site" tool, disabled until the wizard lands (phase 9). The title sits on a
 *  wrapper because a disabled button gets no pointer events and so shows no tooltip. */
function NewSiteTool() {
  return (
    <span title={COMING_SOON}>
      <Button variant="ghost" size="icon-xs" disabled aria-label={`New site (${COMING_SOON})`}>
        <Plus aria-hidden />
      </Button>
    </span>
  );
}

/** The Sites feature: the "Sites" rail level and the list, site or settings pane the path names. */
export function AdhSitesFeature(props: AdhSitesFeatureProps): ReactElement {
  return (
    <RailHostBoundary>
      <SitesFeatureBody {...props} />
    </RailHostBoundary>
  );
}

function SitesFeatureBody({ workspaceSlug, path, navigate }: AdhSitesFeatureProps): ReactElement {
  const scope = useSitesScope(workspaceSlug);
  const view = parseSitesPath(path);
  const manager = scope.status === "ready" && scope.canManage;
  const member = scope.status === "ready" && !scope.canManage;

  const managed = useManagedSites(manager ? scope.ecosystemId : undefined);
  const archivedQuery = useManagedSites(manager ? scope.ecosystemId : undefined, "archived");
  const owned = useOwnerSites(member ? scope.owner : undefined);

  const list = manager ? managed : owned;
  const rows: ReadonlyArray<AdhManagedSite | AdhOwnerSite> | undefined = list.data;
  // The manager's unfiltered list is active and inactive only; filtered anyway so an archived row
  // (a member's visitor list, or a race with an archive) never lands among the live ones.
  const sites = useMemo(() => (rows ?? []).filter((s) => s.state !== "archived"), [rows]);
  const archived: readonly AdhManagedSite[] = (manager ? archivedQuery.data : undefined) ?? [];
  const featureOff = isSitesFeatureOff(list.error);

  const go = (next: SitesView) => navigate(sitesPathOf(next));

  const items: TopicDetailItem[] = sites.map((s, i) => ({
    id: s.slug,
    label: s.title || s.slug,
    sublabel: `${templateName(s.templateKey)} · ${s.state}`,
    icon: <StateDot state={s.state} />,
    dividerAfter: manager && i === sites.length - 1,
  }));
  if (manager) {
    items.push({
      id: ARCHIVED_ROW_ID,
      label: `Archived (${archived.length})`,
      icon: <Archive size={16} aria-hidden />,
    });
  }

  const selectedId =
    view.kind === "list" ? (view.archived && manager ? ARCHIVED_ROW_ID : null) : view.slug;

  const level: TopicLevel = {
    id: "adh-sites",
    title: "Sites",
    itemNoun: "site",
    overview: false,
    items: scope.status === "ready" && !featureOff ? items : [],
    selectedId,
    emptyLabel: list.isPending && scope.status === "ready" ? "Loading…" : "No sites yet",
    busy: scope.status === "loading" || list.isFetching || archivedQuery.isFetching,
    onSelect: (id) => go(id === ARCHIVED_ROW_ID ? { kind: "list", archived: true } : { kind: "site", slug: id }),
    onClear: () => go({ kind: "list" }),
    titleActions: <NewSiteTool />,
  };

  return <StackLevels levels={[level]}>{renderDetail()}</StackLevels>;

  function renderDetail(): ReactElement {
    if (scope.status === "loading") return <EmptyState title="Loading…" />;
    if (scope.status === "error")
      return <EmptyState title="Couldn't load this workspace's sites." description="Reload the page to try again." />;
    if (scope.status === "none" || !scope.ecosystemId)
      return (
        <EmptyState
          title="This workspace has no ecosystem yet."
          description="Sites live in the workspace's ecosystem, so there is nowhere to keep one."
        />
      );
    if (featureOff) return <EmptyState title="Sites isn't turned on for this workspace yet." />;

    return (
      <SitesScopeProvider
        value={{
          ecosystemId: scope.ecosystemId,
          canManage: scope.canManage,
          owner: scope.owner,
          workspaceSlug,
          navigate: go,
        }}
      >
        {view.kind === "site" ? (
          <SiteViewPane key={view.slug} slug={view.slug} />
        ) : view.kind === "settings" ? (
          <SiteSettingsPane key={view.slug} slug={view.slug} />
        ) : list.isPending ? (
          <EmptyState title="Loading…" />
        ) : list.isError ? (
          <EmptyState title="Couldn't load the sites." description={errorText(list.error)} />
        ) : (
          <SitesListPane
            sites={sites}
            archived={archived}
            archivedOpen={view.archived === true}
            canManage={scope.canManage}
          />
        )}
      </SitesScopeProvider>
    );
  }
}
