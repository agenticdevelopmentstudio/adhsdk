// Warm a resource pane's first read before the pane mounts — the idle warmers' building blocks.
//
// A warmer runs outside React (in `requestIdleCallback`, after the workspace has painted), so it
// cannot call the hooks; it passes the client and tenant in. The keys come from the hooks' own
// exported builders and the options from the same `prefetchQuietly` the hover prefetch uses, so a
// warmed entry is exactly the one `useResourceList` / `useResourceItemQuery` will read.

import type { QueryClient } from "@tanstack/react-query";
import { prefetchQuietly } from "./query/prefetch-quietly";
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
