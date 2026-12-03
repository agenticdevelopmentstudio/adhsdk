"use client";

// The workspace change stream: the backend's `GET /v1/workspaces/{slug}/changes` wakes an open
// workspace when its row, members, access, ecosystems, provisioned features or flags change, and
// this module turns each wake into invalidations of exactly the cache keys that data lives under.
//
// The wake carries KINDS and ecosystem ids, never rows: every key it names is re-read through the
// ordinary REST route that already serves it, under the access checks that route already makes.
//
// While a watch is open those keys are kept fresh by push, so they get a long `staleTime`
// ({@link WORKSPACE_PUSHED_STALE_MS}) instead of the client's five minutes. The window is a
// function of how many watches are open: a host that never watches keeps five minutes, and a host
// whose watch closes falls back to five minutes at once.
//
// DEPENDENCIES POINT DOWN. Several keys below are built in feature packages that sit ABOVE this one
// (`@adh-sdk/organizations`, `@adh-sdk/ecosystem-config`, `@adh-sdk/teams`) and may not be imported
// here. {@link WORKSPACE_CHANGE_FEATURE_KEYS} names them as strings, and a test in each of those
// packages checks the name against the key the package builds, so a rename fails a test rather
// than leaving a pane stale in production. The precedent is `PERSISTED_QUERY_PREFIXES`
// (`./query/persist.ts`). A HOST's own keys (the hub's) are never named here: they arrive through
// `extra`.

import { useEffect, useRef } from "react";
import type { InvalidateQueryFilters, Query, QueryClient, QueryKey } from "@tanstack/react-query";
import { connectSse, type SseHandle } from "./stream";
import { getToolkitQueryClient, TOOLKIT_STALE_MS, useToolkitQueryClient } from "./query";
import { pinPushedStaleTimes } from "./query/persist";
import { useTenantId } from "./tenant";
import { WORKSPACE_ROWS_QUERY_KEY, WORKSPACES_QUERY_KEY } from "./workspaces";
import { ORGANIZATIONS_QUERY_KEY } from "./organizations/organizations";
import { HOME_WORKSPACE, workspaceBootstrapKey } from "./workspace-bootstrap-seed";
import { workspaceDefaultEcosystemKey } from "./ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "./ecosystems/use-workspace-hub-ecosystem";
import { ecosystemFeatureKeys } from "./ecosystems/ecosystem-features";
import { workspaceFeaturePath } from "./prefetch";

/** What a `changed` event can name. `all` (never one of these) means "refetch everything". */
export const WORKSPACE_CHANGE_KINDS = [
  "workspace",
  "members",
  "access",
  "ecosystems",
  "features",
  "flags",
] as const;

export type WorkspaceChangeKind = (typeof WORKSPACE_CHANGE_KINDS)[number];

/** How long a pushed key counts as fresh while a watch is open. */
export const WORKSPACE_PUSHED_STALE_MS = 30 * 60 * 1000;

/**
 * A `changed` event's payload, as the backend writes it (`routes/workspaces.ts`). Declared here
 * rather than taken from `@adh-sdk/adh-api-types`, which this package may not import; that
 * package's `data-workspace-changes-wire.test-d.ts` checks the kinds against the spec.
 *
 * The v1 spec spells the ids `ecosystem_ids` (its converter snake-cases every schema property),
 * but the gateway streams SSE through unchanged and the route writes `ecosystemIds`. Both are read.
 */
export interface WorkspaceChangesEvent {
  kinds: Array<WorkspaceChangeKind | "all">;
  ecosystemIds?: string[];
}

/** The workspace a change is resolved against. `ecosystemIds` is empty when the event named none. */
export interface WorkspaceChangeContext {
  tenantId: string | null;
  slug: string;
  ecosystemIds: readonly string[];
}

/** A host's own keys, per kind: invalidated (by prefix) with that kind, and pinned with the rest. */
export type WorkspaceChangeExtra = Partial<Record<WorkspaceChangeKind, readonly QueryKey[]>>;

/**
 * Keys built ABOVE this package, by name. Each entry says where it is built; each of those packages
 * has a test that pins it (see the header).
 */
export const WORKSPACE_CHANGE_FEATURE_KEYS = {
  /** `features/organizations/src/MembersPanel.tsx` (`workspaceMembersQueryKey`). */
  members: "workspace-members",
  /** `features/organizations/src/MembersPanel.tsx` (`workspaceRolesQueryKey`). */
  roles: "workspace-roles",
  /** `features/organizations/src/MembersPanel.tsx` (`workspaceAssignmentsQueryKey`). */
  assignments: "workspace-assignments",
  /** `features/ecosystem-config/src/first-read.ts` (`featureFlagsQuery`). */
  featureFlags: "ecosystem-feature-flags",
  /** `features/teams/src/ItemAccessPanel.tsx` (`itemAccessCacheKey`): a resource cache-key prefix. */
  itemAccess: (slug: string) => `workspace:${slug}:item-access:`,
  /** `features/teams/src/ItemAccessPanel.tsx` (`effectiveAccessCacheKey`): a resource cache-key prefix. */
  effectiveAccess: (slug: string) => `workspace:${slug}:effective-access:`,
} as const;

/**
 * The route segments whose resource lists hold a workspace's ecosystems: each feature that lists
 * them caches the list under its own route (`/<slug>/<segment>`, `workspaceFeaturePath`), through
 * `ecosystemsListKey` in `@adh-sdk/ecosystems` — the Ecosystems feature itself, Products
 * (`features/adh-products/src/warm.ts`) and Games (`features/games/src/warm.ts`).
 */
export const WORKSPACE_ECOSYSTEM_LIST_SEGMENTS = ["ecosystems", "products", "games"] as const;

/** The resource cache keys of the workspace's ecosystem lists, in the default route shape. */
export function workspaceEcosystemListCacheKeys(slug: string): string[] {
  return WORKSPACE_ECOSYSTEM_LIST_SEGMENTS.map((segment) => workspaceFeaturePath({ slug }, segment));
}

const RESOURCE_HEADS = ["resource-list", "resource-item"] as const;

/** Every `resource-list` / `resource-item` entry of `tenantId` whose cache key `match` accepts. */
function resourceEntries(
  tenantId: string | null,
  match: (cacheKey: string) => boolean,
): InvalidateQueryFilters {
  return {
    predicate: (query: Query) => {
      const [head, tenant, cacheKey] = query.queryKey;
      return (
        (head === "resource-list" || head === "resource-item") &&
        tenant === tenantId &&
        typeof cacheKey === "string" &&
        match(cacheKey)
      );
    },
  };
}

/**
 * The cache entries one kind of change makes stale, as `invalidateQueries` filters. The kind-to-key
 * table of the phase 5 design, section 6.
 *
 * `ecosystemFeatureKeys.catalog` is never named: the catalog is a property of the server build, not
 * of a workspace. The bootstrap key is named by every kind that changes what it holds, so a later
 * `startWorkspaceBootstrap` does not reuse a stale answer; it has no observer, so this costs no
 * request.
 */
export function workspaceChangeFilters(
  kind: WorkspaceChangeKind,
  ctx: WorkspaceChangeContext,
): InvalidateQueryFilters[] {
  const { tenantId, slug, ecosystemIds } = ctx;
  const bootstrap: InvalidateQueryFilters = { queryKey: workspaceBootstrapKey(tenantId, slug) };
  switch (kind) {
    case "workspace":
      return [
        { queryKey: WORKSPACES_QUERY_KEY },
        { queryKey: WORKSPACE_ROWS_QUERY_KEY },
        { queryKey: ORGANIZATIONS_QUERY_KEY },
        bootstrap,
      ];
    case "members":
      return [{ queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.members, slug] }, bootstrap];
    case "access": {
      const prefixes = [
        WORKSPACE_CHANGE_FEATURE_KEYS.itemAccess(slug),
        WORKSPACE_CHANGE_FEATURE_KEYS.effectiveAccess(slug),
      ];
      return [
        { queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.roles, slug] },
        { queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.assignments, slug] },
        resourceEntries(tenantId, (cacheKey) => prefixes.some((p) => cacheKey.startsWith(p))),
      ];
    }
    case "ecosystems": {
      const lists = new Set(workspaceEcosystemListCacheKeys(slug));
      return [
        { queryKey: workspaceDefaultEcosystemKey(tenantId, slug) },
        { queryKey: workspaceHubEcosystemKey(tenantId, slug) },
        resourceEntries(tenantId, (cacheKey) => lists.has(cacheKey)),
        bootstrap,
      ];
    }
    case "features":
      if (ecosystemIds.length === 0) {
        return [
          {
            predicate: (query: Query) =>
              query.queryKey[0] === "eco-features" &&
              query.queryKey[1] !== ecosystemFeatureKeys.catalog[1],
          },
          bootstrap,
        ];
      }
      return [
        ...ecosystemIds.flatMap((id) => [
          { queryKey: ecosystemFeatureKeys.provisioned(id) },
          { queryKey: ecosystemFeatureKeys.availability(id) },
        ]),
        bootstrap,
      ];
    case "flags":
      if (ecosystemIds.length === 0) return [{ queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.featureFlags] }];
      return ecosystemIds.map((id) => ({ queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.featureFlags, id] }));
  }
}

/**
 * Read one `changed` payload. `all`, or a payload that does not parse, is every kind with no
 * ecosystem ids (so the per-ecosystem rows fall back to their prefixes). Unknown kinds are dropped.
 */
export function parseWorkspaceChange(data: string): {
  kinds: WorkspaceChangeKind[];
  ecosystemIds: string[];
} {
  const everything = { kinds: [...WORKSPACE_CHANGE_KINDS], ecosystemIds: [] };
  let body: unknown;
  try {
    body = JSON.parse(data);
  } catch {
    return everything;
  }
  if (typeof body !== "object" || body === null) return everything;
  const raw = body as { kinds?: unknown; ecosystemIds?: unknown; ecosystem_ids?: unknown };
  if (!Array.isArray(raw.kinds)) return everything;
  if (raw.kinds.includes("all")) return everything;
  const known = new Set<string>(WORKSPACE_CHANGE_KINDS);
  const kinds = raw.kinds.filter(
    (k): k is WorkspaceChangeKind => typeof k === "string" && known.has(k),
  );
  const ids = raw.ecosystemIds ?? raw.ecosystem_ids;
  const ecosystemIds = Array.isArray(ids) ? ids.filter((id): id is string => typeof id === "string") : [];
  return { kinds, ecosystemIds };
}

/**
 * Invalidate everything `kinds` names for one workspace, plus the host's `extra` keys under those
 * kinds. Fire-and-forget: a mounted reader refetches, an unmounted entry is only marked stale, and
 * a failed refetch is already recorded in its own query's error.
 */
export function invalidateWorkspaceChanges(
  client: QueryClient,
  kinds: readonly WorkspaceChangeKind[],
  ctx: WorkspaceChangeContext,
  extra?: WorkspaceChangeExtra,
): void {
  const filters: InvalidateQueryFilters[] = [];
  for (const kind of kinds) {
    filters.push(...workspaceChangeFilters(kind, ctx));
    for (const queryKey of extra?.[kind] ?? []) filters.push({ queryKey });
  }
  for (const filter of filters) void client.invalidateQueries(filter).catch(() => {});
}

/**
 * The key prefixes a watch on `slug` pins {@link WORKSPACE_PUSHED_STALE_MS} on: every prefix the
 * table invalidates that a `setQueryDefaults` prefix can name, the workspace's route-keyed
 * ecosystem lists, and the host's `extra`.
 *
 * Not the bootstrap key: `startWorkspaceBootstrap` passes its own 30-second `staleTime`. Not the
 * item-access entries: they share the `resource-item` prefix with every resource in the app and
 * are told apart only by a string prefix inside the key, which a key prefix cannot express, so
 * they keep the client's five minutes (and are still invalidated on push).
 */
export function workspacePushedPrefixes(
  tenantId: string | null,
  slug: string,
  extra?: WorkspaceChangeExtra,
): QueryKey[] {
  return [
    WORKSPACES_QUERY_KEY,
    WORKSPACE_ROWS_QUERY_KEY,
    ORGANIZATIONS_QUERY_KEY,
    [WORKSPACE_CHANGE_FEATURE_KEYS.members],
    [WORKSPACE_CHANGE_FEATURE_KEYS.roles],
    [WORKSPACE_CHANGE_FEATURE_KEYS.assignments],
    [workspaceDefaultEcosystemKey(tenantId, slug)[0]],
    [workspaceHubEcosystemKey(tenantId, slug)[0]],
    [ecosystemFeatureKeys.catalog[0]],
    [WORKSPACE_CHANGE_FEATURE_KEYS.featureFlags],
    ...workspaceEcosystemListCacheKeys(slug).flatMap((cacheKey) =>
      RESOURCE_HEADS.map((head) => [head, tenantId, cacheKey]),
    ),
    ...Object.values(extra ?? {}).flatMap((keys) => keys ?? []),
  ];
}

// How many watches are open in this tab. The pinned `staleTime` reads it on every check.
let liveWatchers = 0;

/** The `staleTime` pinned on pushed keys: long while a watch is open, the client default otherwise. */
export function workspacePushedStaleTime(): number {
  return liveWatchers > 0 ? WORKSPACE_PUSHED_STALE_MS : TOOLKIT_STALE_MS;
}

/** Where the backend serves one workspace's change stream. */
export function workspaceChangesUrl(slug: string): string {
  return `/api/v1/workspaces/${encodeURIComponent(slug)}/changes`;
}

export interface WatchWorkspaceChangesOptions {
  tenantId: string | null;
  /** The workspace's slug, as the URL names it. Never `~home`: the backend answers 404 for it. */
  slug: string;
  /** Defaults to the toolkit's client, which holds every key in the table. */
  client?: QueryClient;
  extra?: WorkspaceChangeExtra;
}

/**
 * Open the change stream for one workspace and invalidate what each `changed` event names. Returns
 * a handle whose `close()` stops it; closing twice is harmless. A no-op on the server.
 *
 * With no live stream (no token yet, or the stream closed for good), `connectSse` falls back: the
 * interval only retries the stream (`pollOnInterval: false`: a timer-driven refetch of the whole
 * topology is what push replaces), and window focus invalidates every kind.
 *
 * A change that lands while `EventSource` reconnects after the server's 5-minute close is missed,
 * and its keys stay stale until the next focus in fallback or {@link WORKSPACE_PUSHED_STALE_MS}.
 * Invalidating everything on each reconnect would refetch the topology every 5 minutes, which is
 * most of what the stream removes.
 */
export function watchWorkspaceChanges(opts: WatchWorkspaceChangesOptions): SseHandle {
  if (typeof window === "undefined") return { close() {} };
  const { tenantId, slug, extra } = opts;
  const client = opts.client ?? getToolkitQueryClient();

  liveWatchers += 1;
  pinPushedStaleTimes(client, workspacePushedPrefixes(tenantId, slug, extra), workspacePushedStaleTime);

  const invalidate = (kinds: readonly WorkspaceChangeKind[], ecosystemIds: readonly string[]) =>
    invalidateWorkspaceChanges(client, kinds, { tenantId, slug, ecosystemIds }, extra);

  const stream = connectSse({
    url: workspaceChangesUrl(slug),
    event: ["changed", "ready"],
    onEvent: (data, event) => {
      // `ready` carries `{}`: the stream is open, nothing changed.
      if (event !== "changed") return;
      const change = parseWorkspaceChange(data);
      invalidate(change.kinds, change.ecosystemIds);
    },
    onPoll: () => invalidate(WORKSPACE_CHANGE_KINDS, []),
    pollOnInterval: false,
  });

  let open = true;
  return {
    close() {
      if (!open) return;
      open = false;
      liveWatchers -= 1;
      stream.close();
    },
  };
}

/**
 * Keep the open workspace's topology fresh by push. One watch per (tenant, slug), closed on change
 * or unmount. Does nothing for a null or undefined slug, for `~home`, or on the server.
 *
 * `extra` is compared by value, so an inline literal does not reopen the stream on every render.
 */
export function useWorkspaceChanges(
  slug: string | null | undefined,
  opts?: { extra?: WorkspaceChangeExtra },
): void {
  const tenantId = useTenantId();
  const client = useToolkitQueryClient();
  const extra = opts?.extra;
  const extraSignature = JSON.stringify(extra ?? null);
  const latestExtra = useRef(extra);
  useEffect(() => {
    latestExtra.current = extra;
  }, [extra]);

  useEffect(() => {
    if (!slug || slug === HOME_WORKSPACE) return;
    const handle = watchWorkspaceChanges({ tenantId, slug, client, extra: latestExtra.current });
    return () => handle.close();
    // `extraSignature` stands in for `extra`, whose identity changes on every render.
  }, [tenantId, slug, client, extraSignature]);
}
