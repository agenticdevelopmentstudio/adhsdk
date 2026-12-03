// The Teams pane's first reads — their cache keys and loaders — in one place, so the pane and the
// idle warmer read the same definition and cannot drift apart. (dry)
//
// The pane's first read is a chain: the workspace slug resolves to its default ecosystem (an item
// under `TEAMS_ECOSYSTEM_LOOKUP_KEY`), then the teams list is read under the feature's base path,
// scoped to that ecosystem. `warmTeams` starts the chain from the bootstrap's default ecosystem id
// instead of the round trip.

import {
  prefetchResourceItem,
  prefetchResourceList,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import { teamsApi, type Team } from "@adh-sdk/data/teams";
import { ecosystemsApi } from "@adh-sdk/data/ecosystems";

/** The item cache key the slug → ecosystem lookup is read under, one entry per slug. */
export const TEAMS_ECOSYSTEM_LOOKUP_KEY = "workspace:default-ecosystem-id";

/** The lookup's loader: the slug's default ecosystem id (else ecosystemIdForSlug's fallbacks). */
export const loadTeamsEcosystemId = (slug: string): Promise<string | null> =>
  ecosystemsApi.ecosystemIdForSlug(slug);

/** The base path the hub mounts Teams at, which is also the list's cache key. */
export function teamsBasePath(slug: string): string {
  return `/${slug}/teams`;
}

/** The teams of one ecosystem: the list the pane reads once the lookup has resolved. */
export function loadTeams(ecosystemId: string): Promise<Team[]> {
  return teamsApi.list(ecosystemId);
}

/**
 * Warm the lookup and the first page of the list. The lookup's answer is the bootstrap's default
 * ecosystem id: `ecosystemIdForSlug` answers exactly that whenever the workspace has one, and only
 * falls back to scanning rows when it does not — the case a null id skips. Never throws.
 */
export const warmTeams: WorkspaceWarmer = async (ctx) => {
  const ecosystemId = ctx.defaultEcosystemId;
  if (!ecosystemId) return;
  await prefetchResourceItem<string | null>(
    ctx.client,
    ctx.tenantId,
    TEAMS_ECOSYSTEM_LOOKUP_KEY,
    ctx.slug,
    async () => ecosystemId,
  );
  await prefetchResourceList(ctx.client, ctx.tenantId, teamsBasePath(ctx.slug), () =>
    loadTeams(ecosystemId),
  );
};
