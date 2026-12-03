// The Jobs pane's first reads — the owner's jobs, the template catalog, and the recent runs that
// give each job its last status — as one query definition each, so JobsPane and the idle warmer
// read the same keys and loaders. (dry)

import type { QueryClient, QueryKey } from "@tanstack/react-query";
import type { WorkspaceWarmer } from "@adh-sdk/data";
import { jobsApi, jobsKeys } from "@adh-sdk/data/jobs";

/** How many recent runs are read to show each job's last run. */
export const RECENT_RUNS = 200;

/** The owner's jobs. `workspace` is an organization workspace's slug; omitted for the caller's own. */
export function jobInstancesQuery(workspace: string | undefined) {
  return {
    queryKey: jobsKeys.instances(workspace),
    queryFn: () => jobsApi.list({ workspace }),
  };
}

/** The template catalog offered to the owner. */
export function jobCatalogQuery(workspace: string | undefined) {
  return {
    queryKey: jobsKeys.catalog(workspace),
    queryFn: () => jobsApi.catalog({ workspace }),
  };
}

/** The owner's recent runs, newest first. The pane reads it only once the owner has a job. */
export function jobRecentRunsQuery(workspace: string | undefined) {
  return {
    queryKey: jobsKeys.runs({ limit: RECENT_RUNS }, workspace),
    queryFn: () => jobsApi.runs({ limit: RECENT_RUNS }, { workspace }),
  };
}

/** Fetch one query as a guess: never throws, and a failure leaves no entry for the pane to paint. */
async function fetchQuietly<T>(
  client: QueryClient,
  query: { queryKey: QueryKey; queryFn: () => Promise<T> },
): Promise<T | undefined> {
  try {
    return await client.fetchQuery(query);
  } catch {
    if (client.getQueryState(query.queryKey)?.status === "error") {
      client.removeQueries({ queryKey: query.queryKey, exact: true });
    }
    return undefined;
  }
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
    const [jobs] = await Promise.all([
      fetchQuietly(client, jobInstancesQuery(workspace)),
      fetchQuietly(client, jobCatalogQuery(workspace)),
    ]);
    if ((jobs?.length ?? 0) > 0) await fetchQuietly(client, jobRecentRunsQuery(workspace));
  };
}
