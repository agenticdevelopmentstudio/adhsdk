// The Products rail item's idle warmer.
//
// ProductsFeature mounts EcosystemsFeature `listFirst`, whose first read — before any click — is
// the workspace's OWNED ecosystem list under the feature's base path. (Its other first-render
// reads, the workspace's default ecosystem and the workspace rows, are seeded by the workspace
// bootstrap.) The key and loader come from @adh-sdk/ecosystems' one definition, the same one
// EcosystemsFeature reads, so the warmed rows are the rows the rail would have read.

import { prefetchResourceList, workspaceFeaturePath, type WorkspaceWarmer } from "@adh-sdk/data";
import { ecosystemsListKey, loadEcosystemsList } from "@adh-sdk/ecosystems";

/**
 * Idle warmer for the products rail item. The list is keyed by the base path the host mounts the
 * feature at: the context's route root (the hub's `/<slug>` by default) plus `/products`. Never
 * throws.
 */
export const warmProducts: WorkspaceWarmer = (ctx) =>
  prefetchResourceList(
    ctx.client,
    ctx.tenantId,
    ecosystemsListKey(workspaceFeaturePath(ctx, "products")),
    () => loadEcosystemsList(true, ctx.slug),
  );
