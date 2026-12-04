"use client";

// The toolkit's own react-query runtime — the QueryClient(+Provider) that every
// react-query hook in @adh-sdk/* packages reads.
//
// WHY THE TOOLKIT OWNS THIS: react-query's context only connects a provider and
// a consumer when both import the SAME physical copy of the library. Hosts
// consume these packages via `link:` from outside their pnpm workspace, so a
// host-mounted QueryClientProvider (built from the HOST's react-query copy) is
// invisible to toolkit hooks (resolved to the TOOLKIT's copy) — `useQuery`
// throws "No QueryClient set" even though the host mounts a provider. Bundler
// dedupe can't close that gap (Turbopack resolveAlias has no server-side path
// aliasing), so react-query is instead a REGULAR dependency of the toolkit —
// an implementation detail, like any internal lib — and the provider for it
// ships from here, guaranteed to be the same physical module as the hooks.
//
// HOST CONTRACT: mount <ToolkitQueryProvider> once, above any toolkit feature
// that fetches (EcosystemsFeature, TokensPanel, the ecosystem-invitation
// hooks). A host's OWN queries go through this same client too: import its
// react-query hooks, helpers, classes and types from `@adh-sdk/data/query` —
// the library's whole public surface is re-exported below from the toolkit's
// copy, every type and every runtime value but the few listed there — and use
// `useToolkitQueryClient()` where it would call `useQueryClient()`. A host that
// does that needs no react-query of its own, and should not keep one.
//
// `QueryClientProvider` is deliberately NOT re-exported. It is the one export
// that could undo the point of this module: imported from the toolkit's copy, a
// host's `<QueryClientProvider client={hostClient}>` would publish into the very
// context the toolkit's hooks read, and every toolkit panel under it would fetch
// through the host's client — no session wipe, no persistence, other defaults —
// so after a change of user the next user is served the last one's rows. The
// only provider of the toolkit's context is <ToolkitQueryProvider>, and it hands
// down the toolkit client.
//
// A host that still keeps its own copy gets a separate context and a separate
// cache, and that is the trap: a host mutation that invalidates its own cache
// does not touch this one. The host's `useQueryClient()` is its copy's hook
// reading its copy's context, so `invalidateQueries()` — even fully unscoped —
// sweeps only host-owned queries and silently no-ops on every toolkit query. The
// write lands on the server and the toolkit-rendered view keeps showing
// pre-write data, which reads as "the feature did nothing". The host's cache is
// also never cleared on a change of user and never persisted. Importing the
// hooks from here closes all three; `useToolkitQueryClient` remains the seam for
// a host that cannot yet.
//
// PERSISTENCE is opt-in per host: `configureQueryPersistence({ buster })` (see
// ./persist.ts) keeps an allowlisted slice of this cache in IndexedDB, one entry
// per signed-in user, wiped on sign-out.
//
// CLIENT ONLY. This module is "use client", so a server component importing a
// value from it gets a client reference, not the value. Every react-query
// re-export below is for client components alone. The persistence API and its
// constants also ship from `@adh-sdk/data/query-persist`, which has no "use
// client" and is the import for server code; they are re-exported here too,
// for client callers that already import them from this module.
//
// The defaults below are the platform's single source of truth for how toolkit
// panels fetch (retry once, 5-minute staleness — not react-query's retry-3/
// stale-0), so the SAME panel behaves identically on every host.
//
// NESTING IS A NO-OP, NOT A SECOND CLIENT: "mount once" above is still the rule, but a
// second <ToolkitQueryProvider> further down the same tree (a feature that mounts its own
// alongside a host that already has one at its shell root — the User Settings overlay under
// hub's shell provider is exactly this shape) cannot build a second QueryClient, because
// there is no per-provider client to build: the provider hands down the module-scope
// singleton below, so the inner one publishes the client the outer one already published.
// That matters beyond tidiness. Two real clients under one subtree would mean every panel
// under the inner provider refetching cold on mount (its cache starts empty) and, worse, a
// write inside it invalidating only the throwaway inner cache — the outer panels a moment
// ago showing the same data keep rendering the pre-write state, the identical trap the
// paragraph above describes, just between two of this package's OWN clients instead of a
// host's and this package's. The singleton closes that by construction, so a feature may
// mount the provider it needs without knowing what is above it.
import {
  QueryClient,
  QueryClientContext,
  QueryClientProvider,
  useQueryClient,
  type QueryClient as QueryClientType,
} from "@tanstack/react-query";
import { onSessionChange, readTokenSubject } from "@adh-sdk/auth/client";
import { useContext, useState, type ReactNode } from "react";
import { attachQueryPersistence, changeQueryPersistenceSubject } from "./persist";

// ONE client per browser tab, at MODULE scope — not in component state.
//
// The App Router folds a dynamic segment's VALUE into its React state key, so a topic click
// (`/[workspace]/[[...path]]`) recreates the page subtree and destroys anything held in
// `useState`. Ten sites mount this provider inside that subtree, which is why the `staleTime`
// below has never once applied there: every click started with an empty cache and refetched
// everything. A module-scope client outlives the remount, which is the entire fix.
let browserClient: QueryClientType | undefined;

/**
 * How long a resource list/item survives with no component reading it.
 *
 * Deliberately far longer than the 5-minute `staleTime` below: these bytes are what paints
 * INSTANTLY on the next visit while the re-read settles behind them, so dropping them at the
 * staleness boundary would trade the whole point of the resource hooks — no blank list on a click —
 * for nothing, since a stale seed still repaints and still revalidates.
 */
export const RESOURCE_GC_TIME = 30 * 60 * 1000;

/**
 * The client's default `staleTime`: how long a query counts as fresh when nothing more specific
 * says otherwise. Named so a longer, conditional window (the workspace change stream's, in
 * `../workspace-changes.ts`) can fall back to exactly this when its condition lapses.
 */
export const TOOLKIT_STALE_MS = 5 * 60 * 1000;

function makeQueryClient(): QueryClientType {
  const client = new QueryClient({
    defaultOptions: { queries: { staleTime: TOOLKIT_STALE_MS, retry: 1 } },
  });
  // Pinned on the CLIENT, by key prefix, and not only in the two reading hooks. A cache entry's
  // gcTime is whatever its most recent observer asked for, and the resource hooks are not the only
  // things that create these entries: a prefetch (`prefetchQuery`) and a post-write
  // `setQueryData` both mint one with NO observer at all. Left to the client default those entries
  // would be collected after five minutes — so a hover-warmed item, or the row a create just
  // seeded, would be gone by the time the click that it exists for arrives. Defaults keyed on the
  // shared prefix give every writer of a `resource-*` entry the same lifetime as its readers.
  client.setQueryDefaults(["resource-list"], { gcTime: RESOURCE_GC_TIME });
  client.setQueryDefaults(["resource-item"], { gcTime: RESOURCE_GC_TIME });
  return client;
}

// The principal (`sub`) whose data the cached entries hold. Compared, never trusted for anything
// else — see `watchSession`.
let cachedFor: string | null = null;

/**
 * Empty the cache the moment the signed-in principal changes.
 *
 * The client above is at MODULE scope and survives every remount, which is the whole point — but
 * it also survives a SIGN-OUT and the next sign-in, and nothing else drops it. Cache keys don't
 * save us: the resource keys carry the tenant (`ecosystem_id`), which two users of one ecosystem
 * SHARE, and plenty of toolkit queries are keyed by nothing personal at all (`["api-tokens"]`,
 * `["workspace-members", slug]`). So on a shared machine — sign out, someone else signs in, no
 * reload — the second user is served the first's rows out of cache, instantly, with no refetch to
 * correct them: the entries are still inside the 5-minute `staleTime`, so react-query considers
 * them fresh and never asks the server. A `clear()` is the only thing that is right for ALL of
 * them at once, which is why this lives with the client rather than with any one key.
 *
 * Bound where the browser client is minted, so a client without this guard cannot exist, and so
 * nothing depends on a module-level side effect surviving `"sideEffects": false`.
 *
 * The SUBJECT and not the raw token: a refresh writes a brand-new token for the SAME user every
 * time it runs, and clearing on that would throw away the cache on a timer.
 *
 * `storage` covers the same swap performed in ANOTHER tab of this origin: it fires only in the
 * tabs that did not write, which is exactly the set that would otherwise keep serving the previous
 * account's rows.
 *
 * When the host turned persistence on, the same change also deletes what the device keeps: the
 * previous user's entry, or on sign-out every entry (see `changeQueryPersistenceSubject`).
 */
function watchSession(): void {
  cachedFor = readTokenSubject();
  const check = () => {
    const subject = readTokenSubject();
    if (subject === cachedFor) return;
    const previous = cachedFor;
    cachedFor = subject;
    // The persisted copy follows the memory: the previous user's run stops before the clear (so
    // the clear cannot be written out), the device copy is deleted — the whole store on sign-out —
    // and the next user's entry is restored and watched.
    void changeQueryPersistenceSubject(previous, subject, () => browserClient?.clear());
  };
  onSessionChange(check);
  window.addEventListener("storage", check);
}

/**
 * The toolkit's query client. Callers may pass this to `useQuery`/`useMutation` explicitly rather
 * than relying on {@link ToolkitQueryProvider} being above them — which is what lets a hook used
 * at dozens of call sites cache without every one of those call sites growing a provider.
 */
export function getToolkitQueryClient(): QueryClientType {
  // Server: a FRESH client per call. A shared one would leak one request's data into another
  // request's render — the one case where module scope is exactly wrong.
  if (typeof window === "undefined") return makeQueryClient();
  if (!browserClient) {
    browserClient = makeQueryClient();
    watchSession();
    attachQueryPersistence(browserClient, cachedFor);
  }
  return browserClient;
}

export interface ToolkitQueryProviderProps {
  children: ReactNode;
  /**
   * FOR TESTS ONLY: the client to hand down instead of the toolkit's. A test that needs an isolated
   * cache passes its own here rather than mounting a react-query `QueryClientProvider` (which this
   * package does not export — see the header). Defaults to {@link getToolkitQueryClient}; a host
   * never passes it, since a different client under this provider loses the session wipe and
   * persistence.
   */
  client?: QueryClientType;
}

export function ToolkitQueryProvider({ children, client }: ToolkitQueryProviderProps) {
  // On the SERVER the provider pins one client for its render (`getToolkitQueryClient` mints a new
  // one per call there), so every toolkit hook under it reads the same per-request cache through
  // `useToolkitQueryClient` — which is how data a server component handed down (the workspace
  // bootstrap seed) reaches the hooks. A provider nested under another reuses the outer one's
  // client, so nesting stays a no-op on the server too (see the header). In the browser this is
  // null and nothing changes: the provider hands down the module-scope singleton, as it always has.
  const outer = useContext(QueryClientContext);
  const [serverClient] = useState<QueryClientType | null>(() =>
    typeof window === "undefined" ? (outer ?? getToolkitQueryClient()) : null,
  );
  return (
    <QueryClientProvider client={client ?? serverClient ?? getToolkitQueryClient()}>{children}</QueryClientProvider>
  );
}

/**
 * The client toolkit panels fetch through.
 *
 * IN THE BROWSER it is the module-scope singleton, passed explicitly, so it resolves to the same
 * client whether or not a {@link ToolkitQueryProvider} is mounted above the caller — no "No
 * QueryClient set" throw for a panel rendered outside one. Context is not consulted there.
 *
 * ON THE SERVER there is no singleton (one would leak one request's data into another), so it
 * reads the per-render client a {@link ToolkitQueryProvider} above it put in context; with none,
 * it falls back to a fresh client, exactly as before, and still never throws. Without this every
 * hook call in a server render had its own empty client, and no server-side data could reach any
 * of them.
 */
export function useToolkitQueryClient(): QueryClientType {
  const fromContext = useContext(QueryClientContext);
  return useQueryClient(
    typeof window === "undefined" ? (fromContext ?? getToolkitQueryClient()) : getToolkitQueryClient(),
  );
}

export {
  useBatchRun,
  type BatchItem,
  type BatchRunState,
  type UseBatchRunOptions,
  type BatchRunController,
} from "./use-batch-run";

// The toolkit's react-query, for hosts: import these from here rather than from a copy of your own,
// so every query in the tab shares ONE client, ONE cache and the session wipe (see the header).
//
// EVERY TYPE the library exports comes through `export type *`. The RUNTIME values are listed, and
// these are deliberately left out:
//  - `useQueryClient` — call `useToolkitQueryClient()`, which cannot resolve to a different client
//    than the one the toolkit's hooks read;
//  - `QueryClientProvider`, `QueryClientContext` — the toolkit's context is provided by
//    <ToolkitQueryProvider> alone (see the header);
//  - `IsRestoringProvider` — restore is this package's job (./persist.ts), not a host's;
//  - the library's internals and experiments (`noop`, `replaceEqualDeep`, `partialMatchKey`,
//    `unsetMarker`, `dehydrateQuery`, `defaultScheduler`, `timeoutManager`, `environmentManager`,
//    `experimental_streamedQuery`).
// A left-out value is still visible as a TYPE, so importing it as a value fails at type-check.
export type * from "@tanstack/react-query";
export {
  // hooks
  useQuery,
  useQueries,
  useInfiniteQuery,
  useSuspenseQuery,
  useSuspenseQueries,
  useSuspenseInfiniteQuery,
  usePrefetchQuery,
  usePrefetchInfiniteQuery,
  useMutation,
  useMutationState,
  useIsFetching,
  useIsMutating,
  useIsRestoring,
  useQueryErrorResetBoundary,
  // option helpers
  queryOptions,
  infiniteQueryOptions,
  mutationOptions,
  keepPreviousData,
  skipToken,
  // components
  HydrationBoundary,
  QueryErrorResetBoundary,
  // classes
  QueryClient,
  QueryCache,
  MutationCache,
  Query,
  Mutation,
  QueryObserver,
  QueriesObserver,
  InfiniteQueryObserver,
  MutationObserver,
  CancelledError,
  // hydration
  dehydrate,
  hydrate,
  defaultShouldDehydrateQuery,
  defaultShouldDehydrateMutation,
  // utilities and managers
  hashKey,
  matchQuery,
  matchMutation,
  isCancelledError,
  isServer,
  shouldThrowError,
  focusManager,
  onlineManager,
  notifyManager,
  dataTagSymbol,
  dataTagErrorSymbol,
} from "@tanstack/react-query";

// Also published, without "use client", as `@adh-sdk/data/query-persist` (see the header).
export * from "../query-persist";
