"use client";

// The workspace change stream: the backend's `GET /v1/workspaces/{slug}/changes` wakes an open
// workspace when its row, members, access, ecosystems, provisioned features or flags change, and
// this module turns each wake into invalidations of exactly the cache keys that data lives under.
//
// The wake carries KINDS and ecosystem ids, never rows: every key it names is re-read through the
// ordinary REST route that already serves it, under the access checks that route already makes.
//
// While a watch is open those keys are kept fresh by push, so they get a long `staleTime`
// ({@link WORKSPACE_PUSHED_STALE_MS}) instead of the client's five minutes, but only an entry that
// is (a) owned by a watch whose stream is open now (under one of its workspace's prefixes, or keyed
// by one of its workspace's ecosystems) and (b) was fetched at or after that stream's latest
// `ready`. Anything else keeps five minutes: a host that never watches, a workspace the user has
// left, another workspace's or another ecosystem's entries, the tenant-wide lists, a watch whose
// stream has dropped (reconnecting, or closed into the fallback), and an entry restored from
// IndexedDB or fetched before the stream could push to it.
//
// DEPENDENCIES POINT DOWN. Several keys below are built in feature packages that sit ABOVE this one
// (`@adh-sdk/organizations`, `@adh-sdk/ecosystem-config`, `@adh-sdk/teams`) and may not be imported
// here. {@link WORKSPACE_CHANGE_FEATURE_KEYS} names them as strings, and a test in each of those
// packages checks the name against the key the package builds, so a rename fails a test rather
// than leaving a pane stale in production. The precedent is `PERSISTED_QUERY_PREFIXES`
// (`./query/persist.ts`). A HOST's own keys (the hub's) are never named here: they arrive through
// `extra`.

import { useEffect, useRef } from "react";
import {
  hashKey,
  partialMatchKey,
  type InvalidateQueryFilters,
  type Query,
  type QueryClient,
  type QueryKey,
  type StaleTime,
} from "@tanstack/react-query";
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

/** How long a pushed key counts as fresh while a watch of its workspace is live and pushing. */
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
      // The assignments too: removing a member deletes only the roster row (the backend's
      // `removeTeamMember`), its role assignments stay and `GET /assignments` does not filter by
      // membership, so the access triggers never fire and only `members` says it happened.
      return [
        { queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.members, slug] },
        { queryKey: [WORKSPACE_CHANGE_FEATURE_KEYS.assignments, slug] },
        bootstrap,
      ];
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
 * kinds. Fire-and-forget: with `refetchType` `"active"` (the default) a mounted reader refetches;
 * an unmounted entry, or every entry with `"none"`, is only marked stale, so its next reader or
 * window focus refetches it. A failed refetch is already recorded in its own query's error.
 */
export function invalidateWorkspaceChanges(
  client: QueryClient,
  kinds: readonly WorkspaceChangeKind[],
  ctx: WorkspaceChangeContext,
  extra?: WorkspaceChangeExtra,
  refetchType: "active" | "none" = "active",
): void {
  const filters: InvalidateQueryFilters[] = [];
  for (const kind of kinds) {
    filters.push(...workspaceChangeFilters(kind, ctx));
    for (const queryKey of extra?.[kind] ?? []) filters.push({ queryKey });
  }
  for (const filter of filters) void client.invalidateQueries({ ...filter, refetchType }).catch(() => {});
}

/**
 * The heads of the keys named by ecosystem id rather than slug (`[head, ecosystemId, ...]`). A watch
 * pins them by head, and owns an entry under one only when its id is one of the watch's workspace's
 * own ecosystems ({@link watchEcosystemIds}).
 */
const ECOSYSTEM_KEYED_HEADS: readonly string[] = [
  ecosystemFeatureKeys.catalog[0],
  WORKSPACE_CHANGE_FEATURE_KEYS.featureFlags,
];

/**
 * The key prefixes a watch on `slug` pins {@link WORKSPACE_PUSHED_STALE_MS} on: the workspace's own
 * keys the table invalidates, its route-keyed ecosystem lists, the per-ecosystem heads, and the
 * host's `extra`. They are also how the pinned `staleTime` maps an entry back to the watch it
 * belongs to, so every key that carries the slug is named down to the slug
 * (`["workspace-members", slug]`, not the bare head): a left workspace's entries then match no live
 * watch. The per-ecosystem heads (`eco-features`, `ecosystem-feature-flags`) carry no slug, so the
 * watch owns an entry under them only for its workspace's own ecosystems (see
 * {@link ECOSYSTEM_KEYED_HEADS}); another workspace's ecosystem keeps five minutes.
 *
 * Not the tenant-wide lists (workspaces, rows, organizations): they hold every workspace the user
 * can see, and one watch is told only about its own, so a rename of any other workspace would sit
 * behind a 30-minute `staleTime`. They are still invalidated on this workspace's `workspace` kind.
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
    [WORKSPACE_CHANGE_FEATURE_KEYS.members, slug],
    [WORKSPACE_CHANGE_FEATURE_KEYS.roles, slug],
    [WORKSPACE_CHANGE_FEATURE_KEYS.assignments, slug],
    workspaceDefaultEcosystemKey(tenantId, slug),
    workspaceHubEcosystemKey(tenantId, slug),
    ...ECOSYSTEM_KEYED_HEADS.map((head) => [head]),
    ...workspaceEcosystemListCacheKeys(slug).flatMap((cacheKey) =>
      RESOURCE_HEADS.map((head) => [head, tenantId, cacheKey]),
    ),
    ...Object.values(extra ?? {}).flatMap((keys) => keys ?? []),
  ];
}

/** One open watch handle, as the pinned `staleTime` sees it. */
interface LiveWatch {
  client: QueryClient;
  tenantId: string | null;
  slug: string;
  prefixes: readonly QueryKey[];
  /**
   * When this handle's stream last said `ready` after being down. Null until the first `ready`,
   * and again from the moment the stream errors (a reconnect, or a close into the fallback) until
   * its next `ready`: nothing is pushed in between, so nothing counts as kept current by push.
   */
  since: number | null;
}

// The open watches of this tab, per (tenant, slug). A set, because two watchers of one workspace
// each hold a handle: the workspace stays watched until the last of them closes.
const liveWatches = new Map<string, Set<LiveWatch>>();

const watchKey = (tenantId: string | null, slug: string): string => JSON.stringify([tenantId, slug]);

/**
 * The ecosystems whose `features` and `flags` this watch's stream pushes: the workspace's default
 * (infrastructure) ecosystem and its hub-data ecosystem, as the cache already holds them (the
 * bootstrap seeds both, and every pane that reads per-ecosystem keys resolved one of them first).
 * Both are owned by the workspace, and the backend sends an ecosystem's changes to the workspace
 * its owner chain resolves to (`sync.workspace_key`, migration 0343). An answer not cached yet
 * owns nothing, which only means five minutes.
 */
function watchEcosystemIds(watch: LiveWatch): string[] {
  const ids: string[] = [];
  const defaultEco = watch.client.getQueryData<{ id?: unknown } | null>(
    workspaceDefaultEcosystemKey(watch.tenantId, watch.slug),
  );
  if (typeof defaultEco?.id === "string") ids.push(defaultEco.id);
  const hub = watch.client.getQueryData<unknown>(workspaceHubEcosystemKey(watch.tenantId, watch.slug));
  if (typeof hub === "string") ids.push(hub);
  return ids;
}

/**
 * Whether `watch` owns `queryKey`: the key is under one of its prefixes, and under a per-ecosystem
 * head only for one of the workspace's own ecosystems.
 */
function watchOwns(watch: LiveWatch, queryKey: QueryKey): boolean {
  for (const prefix of watch.prefixes) {
    if (!partialMatchKey(queryKey, prefix)) continue;
    const head = prefix[0];
    if (prefix.length === 1 && typeof head === "string" && ECOSYSTEM_KEYED_HEADS.includes(head)) {
      const id = queryKey[1];
      if (typeof id === "string" && watchEcosystemIds(watch).includes(id)) return true;
      continue;
    }
    return true;
  }
  return false;
}

type PinnedStaleTime = (query: Query<unknown, unknown>) => StaleTime;

/** A `staleTime` default as react-query holds it: a value, a function of the query, or unset. */
type StaleTimeDefault = ReturnType<QueryClient["getQueryDefaults"]>["staleTime"];

/** What a pinned prefix resolved its `staleTime` to before the first pin on it replaced that. */
interface PriorStaleTime {
  prefix: QueryKey;
  staleTime: StaleTimeDefault;
}

/** A client's pinned function, and the prior `staleTime` of every prefix it was pinned on. */
interface ClientPin {
  staleTime: PinnedStaleTime;
  priors: Map<string, PriorStaleTime>;
}

// One pin per client, so pinning again (another slug, a reopened watch) registers the same function.
const clientPins = new WeakMap<QueryClient, ClientPin>();

/**
 * The `staleTime` `query` resolves to when no live watch owns it: what it would have been with no
 * pin. That is the prior default of the longest pinned prefix that matches it (a host's own
 * `setQueryDefaults`, captured when the pin replaced it), else the client's default, else
 * {@link TOOLKIT_STALE_MS}. A function is called with the query, as react-query would have.
 */
function unpinnedStaleTime(client: QueryClient, pin: ClientPin, query: Query<unknown, unknown>): StaleTime {
  let best: PriorStaleTime | undefined;
  for (const prior of pin.priors.values()) {
    if (prior.staleTime === undefined || !partialMatchKey(query.queryKey, prior.prefix)) continue;
    if (!best || prior.prefix.length > best.prefix.length) best = prior;
  }
  const staleTime = best?.staleTime ?? client.getDefaultOptions().queries?.staleTime ?? TOOLKIT_STALE_MS;
  // react-query calls a default's function with the query it resolves for; so does this.
  return typeof staleTime === "function" ? (staleTime as PinnedStaleTime)(query) : staleTime;
}

/**
 * THE RULE. An entry is fresh for {@link WORKSPACE_PUSHED_STALE_MS} only when (a) a watch is live on
 * this client for the workspace its key belongs to ({@link watchOwns}), (b)
 * that watch's stream is open now, and (c) its data was fetched at or after the stream's latest
 * `ready` (`since`). Otherwise what it would have been with no pin ({@link unpinnedStaleTime}, five
 * minutes on the toolkit's client): a left workspace's entries, every entry while the stream is
 * down, and an entry restored from IndexedDB or fetched before the stream (re)opened, which no push
 * could have kept current.
 */
function pushedStaleTime(client: QueryClient, pin: ClientPin, query: Query<unknown, unknown>): StaleTime {
  const fetchedAt = query.state.dataUpdatedAt;
  for (const watches of liveWatches.values()) {
    for (const watch of watches) {
      if (watch.client !== client || watch.since === null || fetchedAt < watch.since) continue;
      if (watchOwns(watch, query.queryKey)) return WORKSPACE_PUSHED_STALE_MS;
    }
  }
  return unpinnedStaleTime(client, pin, query);
}

/**
 * The client's pinned `staleTime` function, after recording the `staleTime` each of `prefixes`
 * resolves to now, unless the pin already covers it. Called just before the pin, so a host default
 * registered on one of these prefixes (or a shorter one) is kept as the fallback rather than
 * silently replaced by five minutes.
 */
function pushedStaleTimeFor(client: QueryClient, prefixes: readonly QueryKey[]): PinnedStaleTime {
  let pin = clientPins.get(client);
  if (!pin) {
    const created: ClientPin = {
      staleTime: (query) => pushedStaleTime(client, created, query),
      priors: new Map(),
    };
    clientPins.set(client, created);
    pin = created;
  }
  for (const prefix of prefixes) {
    const hash = hashKey(prefix);
    if (pin.priors.has(hash)) continue;
    const current = client.getQueryDefaults(prefix).staleTime;
    // A shorter prefix this pin already covers resolves to our own function: not a prior.
    pin.priors.set(hash, { prefix, staleTime: current === pin.staleTime ? undefined : current });
  }
  return pin.staleTime;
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
 * topology is what push replaces), and window focus invalidates every kind. From the stream's
 * first error until its next `ready` the watch's `since` is null, so its entries keep five minutes.
 *
 * A change that lands while the stream is down (`EventSource` reconnecting after the server's
 * 5-minute close, or the fallback) is never pushed. So a `ready` that follows a drop catches up: it
 * marks every kind stale with `refetchType: "none"`, and the entries refetch at their next reader,
 * remount or window focus rather than sitting out 30 minutes. Not `"active"`: the server closes
 * every stream every 5 minutes, and refetching every mounted topology query at each of those, in
 * every open tab, background ones included, is the timer-driven refetch push replaces, paid for a
 * gap of a few seconds. The first `ready` does not catch up: nothing was missed before it.
 */
export function watchWorkspaceChanges(opts: WatchWorkspaceChangesOptions): SseHandle {
  if (typeof window === "undefined") return { close() {} };
  const { tenantId, slug, extra } = opts;
  const client = opts.client ?? getToolkitQueryClient();

  const prefixes = workspacePushedPrefixes(tenantId, slug, extra);
  const watch: LiveWatch = { client, tenantId, slug, prefixes, since: null };
  const key = watchKey(tenantId, slug);
  const watches = liveWatches.get(key) ?? new Set<LiveWatch>();
  watches.add(watch);
  liveWatches.set(key, watches);
  pinPushedStaleTimes(client, prefixes, pushedStaleTimeFor(client, prefixes));
  let open = true;

  const invalidate = (
    kinds: readonly WorkspaceChangeKind[],
    ecosystemIds: readonly string[],
    refetchType: "active" | "none" = "active",
  ) => invalidateWorkspaceChanges(client, kinds, { tenantId, slug, ecosystemIds }, extra, refetchType);
  // Whether the stream has said `ready` before: a later `ready` after a drop is a reconnect.
  let wasReady = false;

  const stream = connectSse({
    url: workspaceChangesUrl(slug),
    event: ["changed", "ready"],
    onEvent: (data, event) => {
      // `ready` carries `{}`: the stream is open, nothing changed. It starts the window in which a
      // fetched entry is kept current by push; a stream that dropped and came back starts a new one.
      if (event !== "changed") {
        if (event === "ready" && open && watch.since === null) {
          watch.since = Date.now();
          // Back after a drop: whatever changed in the gap was not pushed (see the doc above).
          if (wasReady) invalidate(WORKSPACE_CHANGE_KINDS, [], "none");
          wasReady = true;
        }
        return;
      }
      const change = parseWorkspaceChange(data);
      invalidate(change.kinds, change.ecosystemIds);
    },
    // The stream dropped: nothing is pushed until its next `ready`, so nothing counts as pushed.
    onDisconnect: () => {
      watch.since = null;
    },
    onPoll: () => invalidate(WORKSPACE_CHANGE_KINDS, []),
    pollOnInterval: false,
  });

  return {
    close() {
      if (!open) return;
      open = false;
      watches.delete(watch);
      if (watches.size === 0 && liveWatches.get(key) === watches) liveWatches.delete(key);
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
