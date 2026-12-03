import type { QueryClient, QueryKey } from "@tanstack/react-query";
import { RESOURCE_GC_TIME } from "./index";

/**
 * Fetch `key` into `client` as a GUESS: the read a pane is about to want, made before it mounts.
 * The one implementation behind the hover prefetch (`useResourceItemPrefetch`) and the idle
 * warmers (`prefetchResourceList`, `prefetchResourceItem`); not exported from the package.
 *
 * - **Fresh data is left alone.** `fetchQuery` with no `staleTime` of its own takes the client's
 *   default — the same five minutes the resource hooks read under — and resolves the cached value
 *   without a request while it is fresh. An in-flight read of the same key is joined, not doubled.
 * - **The hooks' options.** `retry: false` and `gcTime: RESOURCE_GC_TIME`, as the hooks pass.
 * - **Never throws, never leaves a failure behind.** A rejection is written into the SHARED entry,
 *   so the pane that mounts next would paint "Failed to load" before its own read had a chance. It
 *   is removed — but only while still in error: a real reader may have mounted and succeeded since.
 *
 * Resolves when the guess has settled either way, so a scheduler can bound how many run at once.
 */
export function prefetchQuietly<T>(
  client: QueryClient,
  key: QueryKey,
  queryFn: () => Promise<T>,
): Promise<void> {
  return client
    .fetchQuery({ queryKey: key, queryFn, retry: false, gcTime: RESOURCE_GC_TIME })
    .then(
      () => {},
      () => {},
    )
    .then(() => {
      if (client.getQueryState(key)?.status === "error") {
        client.removeQueries({ queryKey: key, exact: true });
      }
    });
}
