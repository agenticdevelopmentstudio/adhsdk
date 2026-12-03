// The ecosystem-config panes' first reads — their query keys and loaders — in one place, so each
// pane and its idle warmer read the same definition and cannot drift apart. (dry)
//
// The hub mounts these panes as topics of the workspace's DEFAULT ecosystem, behind a gate that
// reads the ecosystem's product site first (`useTopicGate`). So every topic warmer warms that site
// first — `warmProductSite` — and then its own pane's first read, both on the bootstrap's default
// ecosystem id. No id: nothing to warm.

import type { QueryClient, QueryKey } from "@tanstack/react-query";
import { prefetchResourceItem, type WorkspaceWarmer } from "@adh-sdk/data";
import {
  clientAuthApi,
  ecosystemFeatureFlagsApi,
  ecosystemServerBagsApi,
  syncTablesApi,
  type SyncTablesFamily,
} from "@adh-sdk/data/ecosystem-config";
import { PRODUCT_SITE_KEY, productSiteApi } from "@adh-sdk/data/product-sites";

/** The cache key the ecosystem's client auth is read under. An application's override section
 *  reads the same entry for the providers and the ecosystem's settings. */
export const ECOSYSTEM_CLIENT_AUTH_KEY = "ecosystem-client-auth";

/** Feature flags: the query the pane reads (and invalidates after every write). */
export function featureFlagsQuery(ecosystemId: string | undefined) {
  return {
    queryKey: ["ecosystem-feature-flags", ecosystemId] as const,
    queryFn: () => ecosystemFeatureFlagsApi.get(ecosystemId!),
  };
}

/** Server bags: the query the pane reads (and invalidates after every write). */
export function serverBagsQuery(ecosystemId: string | undefined) {
  return {
    queryKey: ["ecosystem-server-bags", ecosystemId] as const,
    queryFn: () => ecosystemServerBagsApi.get(ecosystemId!),
  };
}

/** The sync-table catalog's key. The family is part of it: the two route families read the same
 *  rows, but a write through one must not reseed a cache the other filled under a different
 *  caller's authority. */
export const syncTablesKey = (family: SyncTablesFamily, ecosystemId: string) =>
  ["ecosystem-config", "sync-tables", family, ecosystemId] as const;

/** The sync-table catalog: the query `useSyncTables` reads. */
export function syncTablesQuery(family: SyncTablesFamily, ecosystemId: string | undefined) {
  return {
    queryKey: syncTablesKey(family, ecosystemId ?? ""),
    queryFn: () => syncTablesApi(family).get(ecosystemId!),
  };
}

/**
 * Fetch one plain query into the cache if it is not fresh there, and swallow any failure — a
 * warmer must never throw, and must not leave a failed entry for the pane to paint as an error
 * before it has asked. One attempt: a failed warm is simply a cold pane.
 */
async function warmQuery(
  client: QueryClient,
  query: { queryKey: QueryKey; queryFn: () => Promise<unknown> },
): Promise<void> {
  try {
    await client.fetchQuery({ queryKey: query.queryKey, queryFn: query.queryFn, retry: false });
  } catch {
    if (client.getQueryState(query.queryKey)?.status === "error") {
      client.removeQueries({ queryKey: query.queryKey, exact: true });
    }
  }
}

/**
 * Warm the default ecosystem's product site — `PRODUCT_SITE_KEY`, the entry `useProductSite` and
 * the hub's topic gate read. Exported so every topic warmer, here and in the packages that mount
 * beside these, starts with it. A 404 (an ecosystem that is not a product) is a failed warm and
 * leaves nothing behind; the gate asks again and reads it as "no site". Never throws.
 */
export const warmProductSite: WorkspaceWarmer = async (ctx) => {
  const ecosystemId = ctx.defaultEcosystemId;
  if (!ecosystemId) return;
  await warmQuery(ctx.client, {
    queryKey: PRODUCT_SITE_KEY(ecosystemId),
    queryFn: () => productSiteApi.get(ecosystemId),
  });
};

/** Run the product site's warm, then — still on the default ecosystem — the pane's own. */
function topicWarmer(
  warmPane: (ctx: Parameters<WorkspaceWarmer>[0], ecosystemId: string) => Promise<void>,
): WorkspaceWarmer {
  return async (ctx) => {
    const ecosystemId = ctx.defaultEcosystemId;
    if (!ecosystemId) return;
    await warmProductSite(ctx);
    await warmPane(ctx, ecosystemId);
  };
}

/** The Feature flags topic. */
export const warmFeatureFlags = topicWarmer((ctx, id) =>
  warmQuery(ctx.client, featureFlagsQuery(id)),
);

/** The Server bags topic. */
export const warmServerBags = topicWarmer((ctx, id) =>
  warmQuery(ctx.client, serverBagsQuery(id)),
);

/** The Sync topic: the hub mounts the editor on the `"ecosystem"` route family. */
export const warmSync = topicWarmer((ctx, id) =>
  warmQuery(ctx.client, syncTablesQuery("ecosystem", id)),
);

/** The Auth topic: the ecosystem's client-auth item. */
export const warmClientAuth = topicWarmer((ctx, id) =>
  prefetchResourceItem(ctx.client, ctx.tenantId, ECOSYSTEM_CLIENT_AUTH_KEY, id, clientAuthApi.ecosystem),
);
