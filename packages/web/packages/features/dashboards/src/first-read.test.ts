// @vitest-environment jsdom
//
// The idle warmer writes the exact keys DashboardsFeature reads — built from the shared
// `monitoredSiteGroupsKey` / `monitoredSitesKey` and the data package's `resourceListQueryKey` —
// and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/data/monitored-sites", () => ({
  listGroups: vi.fn(),
  listSites: vi.fn(),
}));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { listGroups, listSites } from "@adh-sdk/data/monitored-sites";
import { monitoredSiteGroupsKey, monitoredSitesKey, warmDashboards } from "./first-read";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const GROUPS = resourceListQueryKey("t1", monitoredSiteGroupsKey("acme"));
const SITES = resourceListQueryKey("t1", monitoredSitesKey("acme"));

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmDashboards", () => {
  it("writes both lists under the keys the feature reads", async () => {
    vi.mocked(listGroups).mockResolvedValue([{ id: "g1" }] as never);
    vi.mocked(listSites).mockResolvedValue([{ id: "s1" }] as never);

    await warmDashboards(ctx);

    expect(client.getQueryData(GROUPS)).toEqual([{ id: "g1" }]);
    expect(client.getQueryData(SITES)).toEqual([{ id: "s1" }]);
    expect(listGroups).toHaveBeenCalledWith({ workspace: "acme" });
    expect(listSites).toHaveBeenCalledWith({ workspace: "acme" });
  });

  it("never throws when a loader fails, and still warms the other list", async () => {
    vi.mocked(listGroups).mockRejectedValue(new Error("boom"));
    vi.mocked(listSites).mockResolvedValue([{ id: "s1" }] as never);

    await expect(warmDashboards(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(GROUPS)).toBeUndefined();
    expect(client.getQueryData(SITES)).toEqual([{ id: "s1" }]);
  });
});
