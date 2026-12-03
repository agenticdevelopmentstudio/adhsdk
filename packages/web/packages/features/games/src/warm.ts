// The Games rail item's idle warmer.
//
// GamesFeature mounts EcosystemsFeature `listFirst`, whose first read — before any click — is the
// workspace's OWNED ecosystem list under the feature's base path. (Its other first-render reads,
// the workspace's default ecosystem and the workspace rows, are seeded by the workspace
// bootstrap; the per-product game reads wait for a selection.) The key and loader come from
// @adh-sdk/ecosystems' one definition, the same one EcosystemsFeature reads.

import { prefetchResourceList, type WorkspaceWarmer } from "@adh-sdk/data";
import { ecosystemsListKey, loadEcosystemsList } from "@adh-sdk/ecosystems";

/** The base path the hub mounts Games at (FleetSiteRoute's `/<workspace>/<segment>`). */
export function gamesBasePath(slug: string): string {
  return `/${slug}/games`;
}

/** Idle warmer for the games rail item: the workspace's owned ecosystem list. Never throws. */
export const warmGames: WorkspaceWarmer = ({ client, tenantId, slug }) =>
  prefetchResourceList(client, tenantId, ecosystemsListKey(gamesBasePath(slug)), () =>
    loadEcosystemsList(true, slug),
  );
