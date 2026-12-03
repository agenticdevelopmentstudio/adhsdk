"use client";

// The Sites feature's entry: it resolves whose sites to show, publishes the "Sites" rail level, and
// renders the pane the path names. Under the hub's rail host the level merges into the shell's one
// stack; with no host, RailHostBoundary renders the stack itself (as ResourceExplorer does).

import { useEffect, useMemo, useRef, type ReactElement } from "react";
import { Archive, Plus } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import type { TopicDetailItem, TopicLevel } from "@adh-sdk/ui/blocks";
import { RailHostBoundary, StackLevels } from "@adh-sdk/resource";
import {
  isSitesFeatureOff,
  ownerSiteAt,
  ownerSitesBySlug,
  pathElsewhere,
  useManagedSites,
  useOwnerSites,
  useSiteEcosystemAddress,
  type AdhManagedSite,
  type AdhOwnerSite,
  type AdhSiteState,
} from "@adh-sdk/data/adh-sites";
import { siteTemplateName } from "./site-badges";
import { parseSitesPath, sitesPathOf, type SitesView } from "./sites-path";
import { SitesScopeProvider, useSitesScope } from "./sites-scope";
import { SitesListPane } from "./SitesListPane";
import { SiteViewPane } from "./SiteViewPane";
import { SiteSettingsPane } from "./SiteSettingsPane";
import { SiteLayoutPane } from "./SiteLayoutPane";
import { NewSiteWizard } from "./NewSiteWizard";

export interface AdhSitesFeatureProps {
  /** The workspace whose sites to show; also the visitor routes' owner handle. */
  workspaceSlug: string;
  /** The path segments below `/<workspace>/sites`. */
  path: readonly string[];
  /** Go to new segments below `/<workspace>/sites`. */
  navigate: (segments: string[]) => void;
  /** The ecosystem whose sites to show, for a host that opens Sites inside one ecosystem (a
   *  product's Sites row). The host renders it only once it knows the viewer manages that
   *  ecosystem, never while that is still loading: it is taken as the manager's. Omitted ⇒ the
   *  workspace's own infrastructure ecosystem, resolved from `workspaceSlug`. */
  ecosystemId?: string;
  /**
   * The site asked for is served at another address now (`/<ecosystem>/sites/<site>`): the host
   * replaces the URL with this path. It is the workspace's old address for a site of another
   * ecosystem it owns (every site's address before migration 0341), sent on the way a visitor is
   * (`AdhSitesVisitorFeature`'s `onMoved`). Not called when the workspace holds a site of that slug
   * itself, nor when the host named `ecosystemId`. A member's rail and list also open, through it,
   * a site of another ecosystem that shares a slug with one of the workspace's own.
   */
  onMoved?: (path: string) => void;
}

/** The rail row that opens the list with Archived unfolded. `@` is never in a slug, so this id
 *  cannot collide with a site's row. */
const ARCHIVED_ROW_ID = "@archived";

/** Why a member's "New site" stays disabled. */
const MANAGERS_ONLY = "Only people who manage this workspace's sites can create one";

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

/** The level's "New site" tool: it opens the wizard for a manager. A member's stays disabled and
 *  says why; the title sits on a wrapper because a disabled button gets no pointer events and so
 *  shows no tooltip. Until the scope resolves it is disabled with no reason given. */
function NewSiteTool({ manager, member, onNew }: { manager: boolean; member: boolean; onNew: () => void }) {
  if (manager)
    return (
      <Button variant="ghost" size="icon-xs" title="New site" aria-label="New site" onClick={onNew}>
        <Plus aria-hidden />
      </Button>
    );
  return (
    <span title={member ? MANAGERS_ONLY : undefined}>
      <Button variant="ghost" size="icon-xs" disabled aria-label={member ? `New site (${MANAGERS_ONLY})` : "New site"}>
        <Plus aria-hidden />
      </Button>
    </span>
  );
}

/** What {@link useMovedSite} needs to know of the workspace's own ecosystem before it decides. */
interface OwnSites {
  /** The scope and, for a manager, the managed lists have settled: neither loading nor re-reading. */
  settled: boolean;
  /** A manager's own lists, archived included, hold the slug: the site is here, whatever the owner
   *  list says (it leaves archived sites out, and may not have re-read a site just made). */
  holdsSlug: boolean;
}

/**
 * Where a site asked for at `/<workspace>/sites/<slug>` is served now, read from the workspace
 * handle's owner list by the visitor pane's rule (`ownerSiteAt`): null while that is the workspace's
 * own site, or no site, or `slug` is undefined. It decides only on settled reads: a cached list
 * re-reading after a write may not hold a site just made, and would send its manager to another
 * ecosystem's site of the same slug. `onMoved` is told once per address (a background re-read can
 * take the answer away and give it back), read through a ref because a host passes a new one on
 * every render.
 */
function useMovedSite(
  slug: string | undefined,
  workspaceSlug: string,
  onMoved: ((path: string) => void) | undefined,
  own: OwnSites,
): string | null {
  const owner = workspaceSlug.toLowerCase();
  const asked = slug !== undefined && onMoved !== undefined;
  const list = useOwnerSites(asked ? owner : undefined);
  const settled = own.settled && list.data !== undefined && !list.isFetching;
  const movedTo = asked && settled && !own.holdsSlug ? ownerSiteAt(list.data, owner, slug).movedTo : null;
  const onMovedRef = useRef(onMoved);
  useEffect(() => {
    onMovedRef.current = onMoved;
  });
  const told = useRef<string | null>(null);
  useEffect(() => {
    if (!movedTo || told.current === movedTo) return;
    told.current = movedTo;
    onMovedRef.current?.(movedTo);
  }, [movedTo]);
  return movedTo;
}

/** The Sites feature: the "Sites" rail level and the list, site, settings or layout pane the path
 *  names, with the new site wizard over the list for `["new"]`. */
export function AdhSitesFeature(props: AdhSitesFeatureProps): ReactElement {
  return (
    <RailHostBoundary>
      <SitesFeatureBody {...props} />
    </RailHostBoundary>
  );
}

function SitesFeatureBody({ workspaceSlug, path, navigate, ecosystemId, onMoved }: AdhSitesFeatureProps): ReactElement {
  const scope = useSitesScope(workspaceSlug, ecosystemId);
  const view = parseSitesPath(path);
  const manager = scope.status === "ready" && scope.canManage;
  const member = scope.status === "ready" && !scope.canManage;

  const managed = useManagedSites(manager ? scope.ecosystemId : undefined);
  const archivedQuery = useManagedSites(manager ? scope.ecosystemId : undefined, "archived");
  const askedSlug = view.kind === "site" && !ecosystemId ? view.slug : undefined;
  const movedTo = useMovedSite(askedSlug, workspaceSlug, onMoved, {
    settled:
      scope.status !== "loading" &&
      (!manager ||
        (!managed.isPending && !managed.isFetching && !archivedQuery.isPending && !archivedQuery.isFetching)),
    holdsSlug:
      manager && [...(managed.data ?? []), ...(archivedQuery.data ?? [])].some((s) => s.slug === askedSlug),
  });
  const owned = useOwnerSites(member ? scope.owner : undefined);
  // The ecosystem's handle in its sites' addresses. The workspace's own ecosystem is named by the
  // workspace, so its slug stands in until the read lands (and for a member, who may not read
  // it); an ecosystem the host named has its own handle, and shows none until it is known.
  const ecoAddress = useSiteEcosystemAddress(manager ? scope.ecosystemId : undefined);
  const siteHandle = ecoAddress.data?.handle ?? (ecosystemId ? undefined : scope.owner);
  // A named ecosystem whose address read failed has no handle to show, and the panes draw `…` in
  // its place: say why, instead of leaving that there with no reason.
  const handleError = !siteHandle && ecoAddress.isError ? errorText(ecoAddress.error) : undefined;

  const list = manager ? managed : owned;
  // A member's list is the workspace's, across every ecosystem it owns, and a slug is unique per
  // ecosystem only. With an `onMoved` every row is shown, and a row served under another handle
  // opens at its own address through it. Without one, a row can only open by its slug below this
  // workspace, so each slug gets one row: the workspace's own site, else the first.
  const redirects = onMoved !== undefined;
  const ownedRows = useMemo(
    () => (owned.data ? (redirects ? owned.data : ownerSitesBySlug(owned.data, scope.owner)) : undefined),
    [owned.data, scope.owner, redirects],
  );
  // The address a member's row opens at when it is not below this workspace; null otherwise.
  const openElsewhere = (site: AdhManagedSite | AdhOwnerSite): string | null =>
    member && onMoved ? pathElsewhere(site, scope.owner) : null;
  const openSite = (site: AdhManagedSite | AdhOwnerSite) => {
    const elsewhere = openElsewhere(site);
    if (elsewhere) onMoved?.(elsewhere);
    else go({ kind: "site", slug: site.slug });
  };
  const rows: ReadonlyArray<AdhManagedSite | AdhOwnerSite> | undefined = manager ? managed.data : ownedRows;
  // The manager's unfiltered list is active and inactive only; filtered anyway so an archived row
  // (a member's visitor list, or a race with an archive) never lands among the live ones.
  const sites = useMemo(() => (rows ?? []).filter((s) => s.state !== "archived"), [rows]);
  const archived: readonly AdhManagedSite[] = (manager ? archivedQuery.data : undefined) ?? [];
  const featureOff = isSitesFeatureOff(list.error);
  // Every slug the ecosystem holds, archived included: the wizard's slug field refuses them.
  const takenSlugs = useMemo<ReadonlySet<string>>(
    () => new Set([...(rows ?? []), ...(archivedQuery.data ?? [])].map((s) => s.slug)),
    [rows, archivedQuery.data],
  );

  const go = (next: SitesView) => navigate(sitesPathOf(next));

  // A row's id is its slug, or for a row served elsewhere the path it opens at: a path starts with
  // `/`, which no slug holds, so the ids never collide and never match the selected slug.
  const elsewhereIds = new Set<string>();
  const rowId = (site: AdhManagedSite | AdhOwnerSite): string => {
    const elsewhere = openElsewhere(site);
    if (!elsewhere) return site.slug;
    elsewhereIds.add(elsewhere);
    return elsewhere;
  };
  const items: TopicDetailItem[] = sites.map((s, i) => ({
    id: rowId(s),
    label: s.title || s.slug,
    sublabel: `${siteTemplateName(s.templateKey)} · ${s.state}`,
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
    view.kind === "list"
      ? view.archived && manager
        ? ARCHIVED_ROW_ID
        : null
      : view.kind === "new"
        ? null
        : view.slug;

  const level: TopicLevel = {
    id: "adh-sites",
    title: "Sites",
    itemNoun: "site",
    overview: false,
    items: scope.status === "ready" && !featureOff ? items : [],
    selectedId,
    emptyLabel: list.isPending && scope.status === "ready" ? "Loading…" : "No sites yet",
    busy: scope.status === "loading" || list.isFetching || archivedQuery.isFetching,
    onSelect: (id) => {
      if (elsewhereIds.has(id)) onMoved?.(id);
      else go(id === ARCHIVED_ROW_ID ? { kind: "list", archived: true } : { kind: "site", slug: id });
    },
    onClear: () => go({ kind: "list" }),
    titleActions: <NewSiteTool manager={manager} member={member} onNew={() => go({ kind: "new" })} />,
  };

  return <StackLevels levels={[level]}>{renderDetail()}</StackLevels>;

  function renderDetail(): ReactElement {
    // On its way to the address the site has now: nothing of this workspace's to draw.
    if (movedTo || scope.status === "loading") return <EmptyState title="Loading…" />;
    if (scope.status === "error")
      return <EmptyState title="Couldn't load this workspace's sites." description="Reload the page to try again." />;
    if (scope.status === "none" || !scope.ecosystemId)
      return (
        <EmptyState
          title="This workspace has no ecosystem yet."
          description="Sites live in the workspace's ecosystem, so there is nowhere to keep one."
        />
      );
    // A host that named the ecosystem (a product's Sites row) is asking about that one, not the
    // workspace's: the workspace's own Sites may well be on.
    if (featureOff)
      return <EmptyState title={`Sites isn't turned on for this ${ecosystemId ? "ecosystem" : "workspace"} yet.`} />;

    return (
      <SitesScopeProvider
        value={{
          ecosystemId: scope.ecosystemId,
          canManage: scope.canManage,
          owner: scope.owner,
          siteHandle,
          workspaceSlug,
          navigate: go,
        }}
      >
        {handleError && (
          <ErrorText error={`Couldn't read this ecosystem's site address: ${handleError}`} className="px-6 pt-4 text-xs" />
        )}
        {view.kind === "site" ? (
          <SiteViewPane key={view.slug} slug={view.slug} />
        ) : view.kind === "layout" ? (
          <SiteLayoutPane key={view.slug} slug={view.slug} />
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
            archivedOpen={view.kind === "list" && view.archived === true}
            canManage={scope.canManage}
            onOpen={openSite}
          />
        )}
        {view.kind === "new" && scope.canManage && (
          <NewSiteWizard
            key={view.templateKey ?? ""}
            initialTemplateKey={view.templateKey}
            takenSlugs={takenSlugs}
            onClose={() => go({ kind: "list" })}
            onCreated={() => {}}
          />
        )}
      </SitesScopeProvider>
    );
  }
}
