// The Organizations rail's first read — the workspace's organizations list — as one query
// definition, so OrganizationsFeature and the idle warmer read the same key and loader. (dry)

import { prefetchQueryQuietly, type FirstReadQuery, type WorkspaceWarmer } from "@adh-sdk/data";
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
export function organizationsListQuery(
  workspaceSlug: string,
): FirstReadQuery<OrganizationListRow[], readonly [...typeof ORGANIZATIONS_QUERY_KEY, string]> {
  return {
    queryKey: [...ORGANIZATIONS_QUERY_KEY, workspaceSlug] as const,
    queryFn: (): Promise<OrganizationListRow[]> => organizationsApi.list(workspaceSlug),
  };
}

/** Idle warmer for the organizations rail item: the list, under the key the feature reads. Never throws. */
export const warmOrganizations: WorkspaceWarmer = async ({ client, slug }) => {
  await prefetchQueryQuietly(client, organizationsListQuery(slug));
};
