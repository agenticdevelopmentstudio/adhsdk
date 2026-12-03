// The Organizations rail's first read — the workspace's organizations list — as one query
// definition, so OrganizationsFeature and the idle warmer read the same key and loader. (dry)

import type { WorkspaceWarmer } from "@adh-sdk/data";
import {
  organizationsApi,
  ORGANIZATIONS_QUERY_KEY,
  type OrganizationListRow,
} from "@adh-sdk/data/organizations";

/**
 * The workspace's organizations list. Keyed BY WORKSPACE, because the answer differs per
 * workspace — a single shared key would serve the previous workspace's rows for one frame after
 * every switch.
 */
export function organizationsListQuery(workspaceSlug: string) {
  return {
    queryKey: [...ORGANIZATIONS_QUERY_KEY, workspaceSlug] as const,
    queryFn: (): Promise<OrganizationListRow[]> => organizationsApi.list(workspaceSlug),
  };
}

/** Idle warmer for the organizations rail item: the list, under the key the feature reads. Never throws. */
export const warmOrganizations: WorkspaceWarmer = async ({ client, slug }) => {
  const query = organizationsListQuery(slug);
  try {
    await client.fetchQuery(query);
  } catch {
    // A warmer is an optimisation: the feature reads (and reports) the list itself. A failure
    // must not sit in the shared entry for the pane to paint before its own read — removed
    // only while still in error, since a real reader may have mounted and succeeded since.
    if (client.getQueryState(query.queryKey)?.status === "error") {
      client.removeQueries({ queryKey: query.queryKey, exact: true });
    }
  }
};
