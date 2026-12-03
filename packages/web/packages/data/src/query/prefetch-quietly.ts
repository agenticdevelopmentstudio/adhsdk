import type { FetchQueryOptions, QueryClient, QueryKey } from "@tanstack/react-query";
import { RESOURCE_GC_TIME } from "./index";

/**
 * Fetch one query into `client` as a GUESS: the read a pane is about to want, made before it
 * mounts. The one body behind every warmer — the resource warmers (`prefetchQuietly`) and the
 * feature panes' own queries alike.
 *
 * - **Fresh data is left alone.** `fetchQuery` takes the `staleTime` in `options`, else the
 *   client's default, and resolves the cached value without a request while it is fresh. An
 *   in-flight read of the same key is joined, not doubled.
 * - **The pane's options.** Pass whatever its `useQuery` passes (`staleTime`, `gcTime`, ...).
 *   `retry` defaults to `false` — a failed guess is simply a cold pane — and nothing else is
 *   forced.
 * - **Never throws, never leaves a failure behind.** A rejection is written into the SHARED entry,
 *   so the pane that mounts next would paint "Failed to load" before its own read had a chance. It
 *   is removed — but only while still in error (a real reader may have mounted and succeeded
 *   since) AND while nothing observes it: `fetchQuery` joins a mounted pane's read already in
 *   flight, so the failure may be the pane's own. Removing an observed entry would strand that
 *   pane on a destroyed query, so its error stays for the pane to show.
 *
 * Resolves when the guess has settled either way, so a scheduler can bound how many run at once.
 * Read the result from the cache (`client.getQueryData`) when it is needed.
 */
export function prefetchQueryQuietly<T, K extends QueryKey = QueryKey>(
  client: QueryClient,
  options: FetchQueryOptions<T, Error, T, K>,
): Promise<void> {
  return client
    .fetchQuery({ retry: false, ...options })
    .then(
      () => {},
      () => {},
    )
    .then(() => {
      const query = client.getQueryCache().find({ queryKey: options.queryKey, exact: true });
      if (query && query.state.status === "error" && query.getObserversCount() === 0) {
        client.removeQueries({ queryKey: options.queryKey, exact: true });
      }
    });
}

/**
 * {@link prefetchQueryQuietly} under the resource hooks' options (`retry: false`,
 * `gcTime: RESOURCE_GC_TIME`): the one implementation behind the hover prefetch
 * (`useResourceItemPrefetch`) and the idle warmers (`prefetchResourceList`,
 * `prefetchResourceItem`).
 */
export function prefetchQuietly<T>(
  client: QueryClient,
  key: QueryKey,
  queryFn: () => Promise<T>,
): Promise<void> {
  return prefetchQueryQuietly(client, { queryKey: key, queryFn, gcTime: RESOURCE_GC_TIME });
}
