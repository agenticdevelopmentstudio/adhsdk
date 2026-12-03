// @vitest-environment jsdom
//
// The idle warmer writes the exact keys JobsPane reads — the shared query definitions, whose keys
// are the data package's `jobsKeys` — reads the runs only when there is a job, as the pane does,
// and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";
import { QueryClient } from "@tanstack/react-query";

vi.mock("@adh-sdk/data/jobs", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/jobs")>();
  return {
    ...actual,
    jobsApi: { ...actual.jobsApi, list: vi.fn(), catalog: vi.fn(), runs: vi.fn() },
  };
});

import type { WorkspaceWarmContext } from "@adh-sdk/data";
import { jobsApi, jobsKeys } from "@adh-sdk/data/jobs";
import {
  RECENT_RUNS,
  jobCatalogQuery,
  jobInstancesQuery,
  jobRecentRunsQuery,
  warmJobsFor,
} from "../first-read";

const client = new QueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmJobsFor", () => {
  it("writes the jobs, catalog and recent runs under the keys the pane reads", async () => {
    vi.mocked(jobsApi.list).mockResolvedValue([{ id: "j1" }] as never);
    vi.mocked(jobsApi.catalog).mockResolvedValue([{ id: "c1" }] as never);
    vi.mocked(jobsApi.runs).mockResolvedValue({ runs: [] } as never);

    await warmJobsFor("acme")(ctx);

    expect(jobInstancesQuery("acme").queryKey).toEqual(jobsKeys.instances("acme"));
    expect(client.getQueryData(jobsKeys.instances("acme"))).toEqual([{ id: "j1" }]);
    expect(client.getQueryData(jobCatalogQuery("acme").queryKey)).toEqual([{ id: "c1" }]);
    expect(client.getQueryData(jobRecentRunsQuery("acme").queryKey)).toEqual({ runs: [] });
    expect(jobsApi.runs).toHaveBeenCalledWith({ limit: RECENT_RUNS }, { workspace: "acme" });
  });

  it("skips the runs when the owner has no job, as the pane does", async () => {
    vi.mocked(jobsApi.list).mockResolvedValue([] as never);
    vi.mocked(jobsApi.catalog).mockResolvedValue([] as never);

    await warmJobsFor(undefined)(ctx);

    expect(client.getQueryData(jobsKeys.instances(undefined))).toEqual([]);
    expect(jobsApi.runs).not.toHaveBeenCalled();
  });

  it("never throws when a loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(jobsApi.list).mockRejectedValue(new Error("boom"));
    vi.mocked(jobsApi.catalog).mockRejectedValue(new Error("boom"));

    await expect(warmJobsFor("acme")(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(jobsKeys.instances("acme"))).toBeUndefined();
    expect(client.getQueryState(jobsKeys.catalog("acme"))).toBeUndefined();
  });
});
