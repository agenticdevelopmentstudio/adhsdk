// The Games rail item's idle warmer.
//
// GamesFeature mounts EcosystemsFeature `listFirst`, whose first read — before any click — is the
// workspace's OWNED ecosystem list under the feature's base path. (Its other first-render reads,
// the workspace's default ecosystem and the workspace rows, are seeded by the workspace
// bootstrap; the per-product game reads wait for a selection.) The key and loader come from
// @adh-sdk/ecosystems' one definition, the same one EcosystemsFeature reads.

import {
  prefetchResourceList,
  workspaceFeaturePath,
  type WorkspaceWarmContext,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import { ecosystemsListKey, loadEcosystemsList } from "@adh-sdk/ecosystems";

/** The base path the host mounts Games at for this workspace: the context's route root (the hub's
 *  `/<workspace>` by default, FleetSiteRoute's `/<workspace>/<segment>`) plus `/games`. */
export function gamesBasePath(ctx: Pick<WorkspaceWarmContext, "slug" | "basePath">): string {
  return workspaceFeaturePath(ctx, "games");
}

/** Idle warmer for the games rail item: the workspace's owned ecosystem list. Never throws. */
export const warmGames: WorkspaceWarmer = (ctx) =>
  prefetchResourceList(ctx.client, ctx.tenantId, ecosystemsListKey(gamesBasePath(ctx)), () =>
    loadEcosystemsList(true, ctx.slug),
  );
