// The Products rail item's idle warmer.
//
// ProductsFeature mounts EcosystemsFeature `listFirst`, whose first read — before any click — is
// the workspace's OWNED ecosystem list under the feature's base path. (Its other first-render
// reads, the workspace's default ecosystem and the workspace rows, are seeded by the workspace
// bootstrap.) The key and loader come from @adh-sdk/ecosystems' one definition, the same one
// EcosystemsFeature reads, so the warmed rows are the rows the rail would have read.

import { prefetchResourceList, type WorkspaceWarmer } from "@adh-sdk/data";
import { ecosystemsListKey, loadEcosystemsList } from "@adh-sdk/ecosystems";

/**
 * Idle warmer for the products rail item. The list is keyed by the host's base path, and the
 * warmer runs for the hub, which mounts the feature at `/<slug>/products`. Never throws.
 */
export const warmProducts: WorkspaceWarmer = ({ client, tenantId, slug }) =>
  prefetchResourceList(client, tenantId, ecosystemsListKey(`/${slug}/products`), () =>
    loadEcosystemsList(true, slug),
  );
