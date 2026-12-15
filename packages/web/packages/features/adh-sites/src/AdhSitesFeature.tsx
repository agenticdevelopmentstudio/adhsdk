"use client";

// The Sites feature's entry: it resolves whose sites to show, publishes the "Sites" rail level, and
// renders the pane the path names. Under the hub's rail host the level merges into the shell's one
// stack; with no host, RailHostBoundary renders the stack itself (as ResourceExplorer does).

import { useEffect, useMemo, useRef, type ReactElement } from "react";
import {
  Archive,
  Boxes,
  Database,
  File,
  Folder,
  LayoutTemplate,
  PanelsTopLeft,
  Pause,
  Plus,
  Settings,
  Terminal,
  type LucideIcon,
} from "lucide-react";
import { Button, buttonVariants } from "@adh-sdk/ui/components/button";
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
  usePrefetchManagedSite,
  useSiteEcosystemAddress,
  type AdhManagedSite,
  type AdhOwnerSite,
  type AdhSiteState,
} from "@adh-sdk/data/adh-sites";
import { SitesLoading } from "./loading";
import { parseSitesPath, sitesPathOf, type SitesView } from "./sites-path";
import { SitesScopeProvider, useSitesScope } from "./sites-scope";
import { ArchivedSitesPane } from "./ArchivedSitesPane";
import { siteDisplayName } from "./site-badges";
import { pageHost, usePageOrigin } from "./site-address";
import { PaneReadError } from "./site-pane-parts";
import { SiteViewPane } from "./SiteViewPane";
import { SiteDataPane } from "./SiteDataPane";
import { SiteFilesPane } from "./SiteFilesPane";
import { SiteSettingsPane } from "./SiteSettingsPane";
import { SiteDesignPane } from "./SiteDesignPane";
import { SiteCliPane } from "./SiteCliPane";
import type { SiteTopicName } from "./SiteTopicFrame";
import { NewSiteWizard } from "./NewSiteWizard";
import { AdhSitesVisitorFeature } from "./AdhSitesVisitorFeature";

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

/** The rail row that opens the Archived detail. `@` is never in a slug, so this id cannot collide
 *  with a site's row. */
const ARCHIVED_ROW_ID = "@archived";

/** A managed site's topic: the view kind it opens (`site` is the Page topic). */
type SiteTopicId = "site" | "settings" | "design" | "data" | "files" | "cli";

/** A managed site's topics, in order: the child level a site row opens. */
const SITE_TOPICS: ReadonlyArray<{ id: SiteTopicId; label: SiteTopicName; Icon: LucideIcon }> = [
  { id: "site", label: "Page", Icon: File },
  { id: "settings", label: "Settings", Icon: Settings },
  { id: "design", label: "Design", Icon: LayoutTemplate },
  { id: "data", label: "Data", Icon: Database },
  { id: "files", label: "Files", Icon: Folder },
  { id: "cli", label: "CLI", Icon: Terminal },
];

/** The topic a site's view shows; none for a view of no site. */
function topicOf(view: SitesView): SiteTopicId | null {
  switch (view.kind) {
    case "site":
    case "settings":
    case "design":
    case "data":
    case "files":
    case "cli":
      return view.kind;
    default:
      return null;
  }
}

/** Why a member's "New site" stays disabled. */
const MANAGERS_ONLY = "Only people who manage this workspace's sites can create one";

function errorText(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}

/** "Sites isn't turned on": who turns it on, and the way to the ecosystem's Features. `named` is a
 *  host that opened Sites inside one ecosystem, which is asking about that one, not the workspace's. */
function SitesFeatureOff({
  workspaceSlug,
  ecosystemId,
  named,
}: {
  workspaceSlug: string;
  ecosystemId: string;
  named: boolean;
}) {
  return (
    <EmptyState
      className="m-6"
      icon={<PanelsTopLeft aria-hidden />}
      title={`Sites isn't turned on for this ${named ? "ecosystem" : "workspace"}`}
      description="Sites is a feature of the workspace's ecosystem. Someone who manages the ecosystem can turn it on under Ecosystems, in the ecosystem's Features."
      action={
        <a
          href={`/${workspaceSlug}/ecosystems/${encodeURIComponent(ecosystemId)}`}
          className={buttonVariants({ variant: "outline", size: "sm" })}
        >
          <Boxes aria-hidden />
          Open Ecosystems
        </a>
      }
    />
  );
}

/** A rail row's icon: the site's state by shape, not colour alone (a filled dot for active, a pause
 *  glyph for inactive), named for assistive tech and in a tooltip. */
function SiteRowIcon({ state }: { state: AdhSiteState }) {
  const label = state === "active" ? "Active" : state === "inactive" ? "Inactive" : "Archived";
  return (
    <span role="img" aria-label={label} title={label} className="flex size-4 items-center justify-center">
      {state === "active" ? (
        <span className="size-2 rounded-full bg-apt-green" />
      ) : state === "inactive" ? (
        <Pause size={14} className="text-apt-orange" aria-hidden />
      ) : (
        <Archive size={14} className="text-apt-text-dim" aria-hidden />
      )}
    </span>
  );
}

/** The detail for an empty list: what a site is and where it lives, and one New site action. A
 *  member's stays disabled and says why; the tooltip sits on a wrapper because a disabled button
 *  gets no pointer events. */
function NoSitesYet({
  siteHandle,
  canManage,
  onNew,
}: {
  siteHandle: string | undefined;
  canManage: boolean;
  onNew: () => void;
}) {
  const code = "rounded bg-apt-surface-2 px-1 font-mono";
  // An example, not a real site: the page's own host as plain text, never a link.
  const host = pageHost(usePageOrigin());
  return (
    <div className="p-6">
      <EmptyState
        icon={<PanelsTopLeft aria-hidden />}
        title={<span className="text-base font-semibold text-apt-text">No sites yet</span>}
        description={
          <>
            A site is a small live page at{" "}
            <code className={code}>{`${host}/${siteHandle ?? "…"}/sites/<name>`}</code>. You pick a
            starting layout, then send it data. The page updates as the data arrives.
          </>
        }
        action={
          canManage ? (
            <Button onClick={onNew}>
              <Plus aria-hidden />
              New site
            </Button>
          ) : (
            <span title={MANAGERS_ONLY} className="inline-flex">
              <Button disabled aria-label={`New site (${MANAGERS_ONLY})`}>
                <Plus aria-hidden />
                New site
              </Button>
            </span>
          )
        }
      />
    </div>
  );
}

/** What {@link useMovedSite} needs to know of the workspace's own ecosystem before it decides. */
interface OwnSites {
  /** The scope and, for a manager, the managed lists have settled: neither loading nor re-reading. */
  settled: boolean;
  /** The viewer manages the workspace's own ecosystem (the manager view, not a member's list). */
  manager: boolean;
  /** A manager's own lists, archived included, hold the slug: the site is here, whatever the owner
   *  list says (it leaves archived sites out, and may not have re-read a site just made). */
  holdsSlug: boolean;
}

/** What {@link useMovedSite} answers. */
interface MovedSite {
  /** The path the site is served at now, when that is not below the workspace; else null. */
  movedTo: string | null;
  /**
   * A manager asked for a site their workspace's own ecosystem does not hold, and the owner list
   * names one served at this very address by another ecosystem the workspace's owner has: the
   * Personal ecosystem, whose sites are addressed by the account's slug too (adhbackend migration
   * 0360). The manager view has nothing of it to draw, so the page shows it as a visitor sees it.
   */
  servedHere: boolean;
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
): MovedSite {
  const owner = workspaceSlug.toLowerCase();
  const asked = slug !== undefined && onMoved !== undefined;
  const list = useOwnerSites(asked ? owner : undefined);
  const settled = own.settled && list.data !== undefined && !list.isFetching;
  const at = asked && settled && !own.holdsSlug ? ownerSiteAt(list.data, owner, slug) : null;
  const movedTo = at?.movedTo ?? null;
  const servedHere = own.manager && at !== null && at.site !== undefined && at.movedTo === null;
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
  return { movedTo, servedHere };
}

/** The Sites feature: the "Sites" rail level and the list, or a site's topic pane, the path names,
 *  with the new site wizard over the list for `["new"]`. */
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
  const { movedTo, servedHere } = useMovedSite(askedSlug, workspaceSlug, onMoved, {
    manager,
    settled:
      scope.status !== "loading" &&
      (!manager ||
        (!managed.isPending && !managed.isFetching && !archivedQuery.isPending && !archivedQuery.isFetching)),
    holdsSlug:
      manager && [...(managed.data ?? []), ...(archivedQuery.data ?? [])].some((s) => s.slug === askedSlug),
  });
  const owned = useOwnerSites(member ? scope.owner : undefined);
  const prefetchSite = usePrefetchManagedSite(manager ? scope.ecosystemId : undefined);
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
    label: siteDisplayName(s),
    icon: <SiteRowIcon state={s.state} />,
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
    // With nothing selected the detail is the shared select hint, worded for the viewer's role.
    // Only while there are sites to select: an empty list, a load and an error draw their own
    // state in the detail (the Archived row alone is nothing to point at).
    overview: scope.status === "ready" && !featureOff && sites.length > 0,
    overviewTitle: manager ? "Select a site to view or edit it here." : "Select a site to view it here.",
    overviewHelp: manager
      ? "A site is a small live page that you or your models publish and feed with data. Pick one from the list, or add one with + in the list's toolbar."
      : "These are the sites this workspace shares with you.",
    items: scope.status === "ready" && !featureOff ? items : [],
    selectedId,
    emptyLabel: list.isPending && scope.status === "ready" ? "Loading…" : "No sites yet",
    busy: scope.status === "loading" || list.isFetching || archivedQuery.isFetching,
    onSelect: (id) => {
      if (elsewhereIds.has(id)) onMoved?.(id);
      else go(id === ARCHIVED_ROW_ID ? { kind: "list", archived: true } : { kind: "site", slug: id });
    },
    onClear: () => go({ kind: "list" }),
    // The level's own `+`. A member sees it disabled, saying why; until the scope resolves it is
    // disabled with no reason given.
    ...(manager
      ? { onNew: () => go({ kind: "new" }), newLabel: "New site", newActive: view.kind === "new" }
      : { newDisabled: true, newLabel: "New site", newDisabledReason: member ? MANAGERS_ONLY : undefined }),
    // Warm the site's read on hover or focus, so its frame and page are ready when it is chosen.
    onPrefetch: (id) => {
      if (manager && id !== ARCHIVED_ROW_ID && !elsewhereIds.has(id)) prefetchSite(id);
    },
  };

  // A manager's site opens a child level of its six topics; a member's site is its page alone.
  const openSlug = manager && "slug" in view ? view.slug : undefined;
  const openSite = openSlug !== undefined ? sites.find((s) => s.slug === openSlug) : undefined;
  const topicsLevel: TopicLevel | null =
    openSlug !== undefined && !featureOff
      ? {
          id: "adh-site-topics",
          title: openSite ? siteDisplayName(openSite) : openSlug,
          items: SITE_TOPICS.map(({ id, label, Icon }) => ({ id, label, icon: <Icon size={16} aria-hidden /> })),
          selectedId: topicOf(view),
          onSelect: (id) => {
            const topic = SITE_TOPICS.find((t) => t.id === id)?.id ?? "site";
            go({ kind: topic, slug: openSlug });
          },
          // The site's own address is its Page topic, so this level always has a selection:
          // clearing it lands on Page, and the narrow stack's Back reveals the topics instead.
          onClear: () => go({ kind: "site", slug: openSlug }),
          persistentSelection: true,
        }
      : null;

  return (
    <StackLevels levels={topicsLevel ? [level, topicsLevel] : [level]}>{renderDetail()}</StackLevels>
  );

  function renderDetail(): ReactElement {
    // On its way to the address the site has now: nothing of this workspace's to draw.
    if (movedTo || scope.status === "loading") return <SitesLoading />;
    // A site of the owner's other ecosystem at this same address: shown as its visitors see it.
    if (servedHere)
      return (
        <AdhSitesVisitorFeature
          owner={workspaceSlug.toLowerCase()}
          path={path}
          navigate={navigate}
          signInHref=""
          onMoved={onMoved}
        />
      );
    if (scope.status === "error")
      return (
        <PaneReadError
          title="Couldn't load this workspace's sites"
          error={scope.error ? errorText(scope.error) : undefined}
          onRetry={scope.retry}
        />
      );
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
      return (
        <SitesFeatureOff workspaceSlug={workspaceSlug} ecosystemId={scope.ecosystemId} named={Boolean(ecosystemId)} />
      );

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
        {view.kind === "site" || (!scope.canManage && "slug" in view) ? (
          // A member's every view of a site is its page: the other topics are a manager's.
          <SiteViewPane key={`view-${view.slug}`} slug={view.slug} />
        ) : view.kind === "settings" ? (
          <SiteSettingsPane key={`settings-${view.slug}`} slug={view.slug} />
        ) : view.kind === "design" ? (
          <SiteDesignPane key={`design-${view.slug}`} slug={view.slug} />
        ) : view.kind === "data" ? (
          <SiteDataPane key={`data-${view.slug}`} slug={view.slug} />
        ) : view.kind === "files" ? (
          <SiteFilesPane key={`files-${view.slug}`} slug={view.slug} />
        ) : view.kind === "cli" ? (
          <SiteCliPane key={`cli-${view.slug}`} slug={view.slug} />
        ) : view.kind === "list" && view.archived && scope.canManage ? (
          <ArchivedSitesPane />
        ) : list.isPending ? (
          <SitesLoading />
        ) : list.isError ? (
          <PaneReadError
            title="Couldn't load this workspace's sites"
            error={errorText(list.error)}
            onRetry={() => void list.refetch()}
          />
        ) : sites.length === 0 ? (
          <NoSitesYet siteHandle={siteHandle} canManage={scope.canManage} onNew={() => go({ kind: "new" })} />
        ) : null}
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
