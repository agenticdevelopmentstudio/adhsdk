"use client";

// react-query wrappers over `syncTablesApi`, which calls the one ecosystem route family. Each hook
// takes only the ecosystem id, and the cache key is that ecosystem's catalog.

import {
  useMutation,
  useQuery,
  useQueryClient,
  type UseMutationResult,
  type UseQueryResult,
} from "@tanstack/react-query";
import { syncTablesApi, type SyncTableEnrollment } from "@adh-sdk/data/ecosystem-config";
import { syncTablesKey, syncTablesQuery } from "./first-read";

// The key and the read live in first-read.ts, which the idle warmer reads too.
export { syncTablesKey };

/** A catalog write: answers the full catalog, as every sync-tables write does. */
export type SyncCatalogWrite<TVars> = UseMutationResult<SyncTableEnrollment[], Error, TVars>;

/** The enrollment catalog for one ecosystem (idle until an id is given). */
export function useSyncTables(
  ecosystemId: string | undefined,
): UseQueryResult<SyncTableEnrollment[], Error> {
  return useQuery({ ...syncTablesQuery(ecosystemId), enabled: !!ecosystemId });
}

/** Every write answers the full catalog: reseed from it, then refetch once things settle, because
 *  two overlapping writes can settle out of order and leave a stale last-writer reseed. */
function useCatalogWrite<TVars>(
  ecosystemId: string | undefined,
  write: (ecosystemId: string, vars: TVars) => Promise<SyncTableEnrollment[]>,
): SyncCatalogWrite<TVars> {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (vars: TVars) => write(ecosystemId!, vars),
    onSuccess: (tables) => {
      if (ecosystemId) qc.setQueryData(syncTablesKey(ecosystemId), tables);
    },
    onSettled: () => {
      if (ecosystemId) void qc.invalidateQueries({ queryKey: syncTablesKey(ecosystemId) });
    },
  });
}

/** Set one resource's override. */
export function useSetSyncOverride(
  ecosystemId: string | undefined,
): SyncCatalogWrite<{ resource: string; enabled: boolean }> {
  return useCatalogWrite(
    ecosystemId,
    (id, { resource, enabled }: { resource: string; enabled: boolean }) =>
      syncTablesApi.setOverride(id, resource, enabled),
  );
}

/** Clear one resource's override, back to its default. */
export function useClearSyncOverride(
  ecosystemId: string | undefined,
): SyncCatalogWrite<string> {
  return useCatalogWrite(ecosystemId, (id, resource: string) =>
    syncTablesApi.clearOverride(id, resource),
  );
}
