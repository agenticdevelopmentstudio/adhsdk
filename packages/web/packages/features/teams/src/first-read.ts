// The Teams pane's first reads — their cache keys and loaders — in one place, so the pane and the
// idle warmer read the same definition and cannot drift apart. (dry)
//
// The pane's first read is a chain: the workspace slug resolves to its ecosystem (an item under
// `TEAMS_ECOSYSTEM_LOOKUP_KEY`, answered by `ecosystemIdForSlug`), then the teams list is read under
// the feature's base path, scoped to that ecosystem. `warmTeams` runs the same chain, with the same
// lookup loader under the same key: the lookup is never answered with a guess.

import {
  prefetchResourceItem,
  prefetchResourceList,
  resourceItemQueryKey,
  workspaceFeaturePath,
  type WorkspaceWarmContext,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import { teamsApi, type Team } from "@adh-sdk/data/teams";
import { ecosystemsApi } from "@adh-sdk/data/ecosystems";

/** The item cache key the slug → ecosystem lookup is read under, one entry per slug. */
export const TEAMS_ECOSYSTEM_LOOKUP_KEY = "workspace:default-ecosystem-id";

/** The lookup's loader: the slug's default ecosystem id (else ecosystemIdForSlug's fallbacks). */
export const loadTeamsEcosystemId = (slug: string): Promise<string | null> =>
  ecosystemsApi.ecosystemIdForSlug(slug);

/** The base path the host mounts Teams at for this workspace (the context's route root, the hub's
 *  `/<slug>` by default, plus `/teams`), which is also the list's cache key. */
export function teamsBasePath(ctx: Pick<WorkspaceWarmContext, "slug" | "basePath">): string {
  return workspaceFeaturePath(ctx, "teams");
}

/** The teams of one ecosystem: the list the pane reads once the lookup has resolved. */
export function loadTeams(ecosystemId: string): Promise<Team[]> {
  return teamsApi.list(ecosystemId);
}

/**
 * Warm the lookup and the first page of the list. The lookup runs the pane's own loader
 * (`loadTeamsEcosystemId`, i.e. `ecosystemIdForSlug`) under the pane's key — never the bootstrap's
 * default ecosystem id, which is not the lookup's answer for every workspace — and the list is
 * warmed only once the lookup has resolved to an ecosystem. Never throws.
 */
export const warmTeams: WorkspaceWarmer = async (ctx) => {
  await prefetchResourceItem<string | null>(
    ctx.client,
    ctx.tenantId,
    TEAMS_ECOSYSTEM_LOOKUP_KEY,
    ctx.slug,
    loadTeamsEcosystemId,
  );
  const ecosystemId = ctx.client.getQueryData<string | null>(
    resourceItemQueryKey(ctx.tenantId, TEAMS_ECOSYSTEM_LOOKUP_KEY, ctx.slug),
  );
  if (!ecosystemId) return;
  await prefetchResourceList(ctx.client, ctx.tenantId, teamsBasePath(ctx), () =>
    loadTeams(ecosystemId),
  );
};
