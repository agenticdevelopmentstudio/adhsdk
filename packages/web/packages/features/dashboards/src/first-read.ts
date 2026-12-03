// The Dashboards feature's first reads — the monitored-site groups and sites lists — as one
// definition each, so DashboardsFeature and the idle warmer read the same keys and loaders. (dry)

import { prefetchResourceList, type WorkspaceWarmer } from "@adh-sdk/data";
import {
  listGroups,
  listSites,
  type SiteGroupView,
  type SiteView,
} from "@adh-sdk/data/monitored-sites";

/** The groups list's cache key, scoped to the workspace. */
export function monitoredSiteGroupsKey(workspaceSlug: string | undefined): string {
  return `workspace:${workspaceSlug ?? ""}:monitored-site-groups`;
}

/** The sites list's cache key, scoped to the workspace. */
export function monitoredSitesKey(workspaceSlug: string | undefined): string {
  return `workspace:${workspaceSlug ?? ""}:monitored-sites`;
}

/** The workspace's monitored-site groups. */
export function loadMonitoredSiteGroups(workspaceSlug: string | undefined): Promise<SiteGroupView[]> {
  return listGroups({ workspace: workspaceSlug });
}

/** The workspace's monitored sites. */
export function loadMonitoredSites(workspaceSlug: string | undefined): Promise<SiteView[]> {
  return listSites({ workspace: workspaceSlug });
}

/** Idle warmer for the dashboards rail item: both lists the feature paints first. Never throws. */
export const warmDashboards: WorkspaceWarmer = async ({ client, tenantId, slug }) => {
  await Promise.all([
    prefetchResourceList(client, tenantId, monitoredSiteGroupsKey(slug), () =>
      loadMonitoredSiteGroups(slug),
    ),
    prefetchResourceList(client, tenantId, monitoredSitesKey(slug), () => loadMonitoredSites(slug)),
  ]);
};
