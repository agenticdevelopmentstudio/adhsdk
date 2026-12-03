// Warm a resource pane's first read before the pane mounts — the idle warmers' building blocks.
//
// A warmer runs outside React (in `requestIdleCallback`, after the workspace has painted), so it
// cannot call the hooks; it passes the client and tenant in. The keys come from the hooks' own
// exported builders and the options from the same `prefetchQuietly` the hover prefetch uses, so a
// warmed entry is exactly the one `useResourceList` / `useResourceItemQuery` will read.

import type { QueryClient, QueryKey } from "@tanstack/react-query";
import { prefetchQuietly } from "./query/prefetch-quietly";

export { prefetchQueryQuietly } from "./query/prefetch-quietly";
import { resourceItemQueryKey } from "./use-resource-item";
import { resourceListQueryKey } from "./use-resource-list";

/**
 * Fetch the list `useResourceList(cacheKey, load)` reads into `client`, unless the key already
 * holds fresh data (or a read of it is in flight, which is joined). Never throws; resolves once
 * the read has settled, and a failure leaves no entry behind for the pane to paint as an error.
 *
 * `load` must be the hook's loader for `cacheKey` — the same function, from one shared definition,
 * or the warmed rows are not the rows the pane would have read.
 */
export function prefetchResourceList<T>(
  client: QueryClient,
  tenantId: string | null,
  cacheKey: string,
  load: () => Promise<T[]>,
): Promise<void> {
  return prefetchQuietly(client, resourceListQueryKey(tenantId, cacheKey), load);
}

/**
 * Fetch the item `useResourceItemQuery(cacheKey, id, load)` reads into `client`, with the same
 * guarantees as {@link prefetchResourceList}.
 */
export function prefetchResourceItem<T>(
  client: QueryClient,
  tenantId: string | null,
  cacheKey: string,
  id: string,
  load: (id: string) => Promise<T>,
): Promise<void> {
  return prefetchQuietly(client, resourceItemQueryKey(tenantId, cacheKey, id), () => load(id));
}

/**
 * What a rail feature's idle warmer is handed. The hub fills it from the workspace bootstrap, so a
 * warmer whose pane chains on the default or hub ecosystem starts from the seeded id instead of a
 * round trip. A null id means the bootstrap did not learn it: the warmer skips that chain.
 */
export interface WorkspaceWarmContext {
  client: QueryClient;
  tenantId: string | null;
  slug: string;
  defaultEcosystemId: string | null;
  hubEcosystemId: string | null;
  /**
   * The workspace's route root: the path under which the host mounts the feature panes, so a
   * pane for segment `teams` is mounted at `${basePath}/teams`. Several panes key their first
   * read by the base path they are mounted at, so a warmer for one of them must build that same
   * path or it fills an entry the pane never reads. Defaults to `/${slug}`, the hub's routes
   * (`/<workspace>/<segment>`); a host that mounts the panes elsewhere (say `/admin/<slug>`) passes
   * its own. Build a pane's path with {@link workspaceFeaturePath}, never by hand.
   */
  basePath?: string;
}

/**
 * The base path the host mounts the feature at `segment` under, for a warmer's cache key:
 * `${ctx.basePath ?? `/${ctx.slug}`}/${segment}`. The one rule every route-keyed warmer uses.
 */
export function workspaceFeaturePath(
  ctx: Pick<WorkspaceWarmContext, "slug" | "basePath">,
  segment: string,
): string {
  return `${ctx.basePath ?? `/${ctx.slug}`}/${segment}`;
}

/** One rail feature's warmer: fetches that feature's first read; never throws. */
export type WorkspaceWarmer = (ctx: WorkspaceWarmContext) => Promise<void>;

/**
 * One query's definition — its key and its loader — shared by the pane that reads it (`useQuery`)
 * and the warmer that warms it (`prefetchQueryQuietly`). Name it as an exported factory's return
 * type: an inferred one can name a react-query or package-private type the declaration build
 * cannot reach (TS2742), and a loader change would silently change the key or data the readers
 * depend on.
 */
export interface FirstReadQuery<T, K extends QueryKey = QueryKey> {
  queryKey: K;
  queryFn: () => Promise<T>;
}
