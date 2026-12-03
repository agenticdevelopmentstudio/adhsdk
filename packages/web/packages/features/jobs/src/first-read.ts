// The Jobs pane's first reads — the owner's jobs, the template catalog, and the recent runs that
// give each job its last status — as one query definition each, so JobsPane and the idle warmer
// read the same keys and loaders. (dry)

import { prefetchQueryQuietly, type FirstReadQuery, type WorkspaceWarmer } from "@adh-sdk/data";
import {
  jobsApi,
  jobsKeys,
  type JobCatalogTemplate,
  type JobInstance,
  type JobRunPage,
} from "@adh-sdk/data/jobs";

/** How many recent runs are read to show each job's last run. */
export const RECENT_RUNS = 200;

/** The owner's jobs. `workspace` is an organization workspace's slug; omitted for the caller's own. */
export function jobInstancesQuery(
  workspace: string | undefined,
): FirstReadQuery<JobInstance[], ReturnType<typeof jobsKeys.instances>> {
  return {
    queryKey: jobsKeys.instances(workspace),
    queryFn: () => jobsApi.list({ workspace }),
  };
}

/** The template catalog offered to the owner. */
export function jobCatalogQuery(
  workspace: string | undefined,
): FirstReadQuery<JobCatalogTemplate[], ReturnType<typeof jobsKeys.catalog>> {
  return {
    queryKey: jobsKeys.catalog(workspace),
    queryFn: () => jobsApi.catalog({ workspace }),
  };
}

/** The owner's recent runs, newest first. The pane reads it only once the owner has a job. */
export function jobRecentRunsQuery(
  workspace: string | undefined,
): FirstReadQuery<JobRunPage, ReturnType<typeof jobsKeys.runs>> {
  return {
    queryKey: jobsKeys.runs({ limit: RECENT_RUNS }, workspace),
    queryFn: () => jobsApi.runs({ limit: RECENT_RUNS }, { workspace }),
  };
}

/**
 * The idle warmer for one jobs OWNER. Whose jobs a workspace shows is the host's call — the hub
 * passes an ORGANIZATION workspace's slug and nothing for a personal one (the caller's own jobs) —
 * and the warm context does not carry the workspace's kind, so the host names the owner here, the
 * same value it hands JobsPane's `workspace` prop. Warms the jobs and the catalog together, then the
 * recent runs only when there is a job, as the pane does. Never throws.
 */
export function warmJobsFor(workspace: string | undefined): WorkspaceWarmer {
  return async ({ client }) => {
    const instances = jobInstancesQuery(workspace);
    await Promise.all([
      prefetchQueryQuietly(client, instances),
      prefetchQueryQuietly(client, jobCatalogQuery(workspace)),
    ]);
    const jobs = client.getQueryData<Awaited<ReturnType<typeof instances.queryFn>>>(instances.queryKey);
    if ((jobs?.length ?? 0) > 0) await prefetchQueryQuietly(client, jobRecentRunsQuery(workspace));
  };
}
