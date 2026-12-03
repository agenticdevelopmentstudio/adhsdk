// @vitest-environment jsdom
//
// The Games warmer writes the exact key the rail reads — the workspace's owned ecosystem list
// under the games base path — and never throws on a failing loader. It needs only the slug, so
// it warms even a workspace with no default ecosystem.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/data/ecosystems", () => ({
  ecosystemsApi: { listForWorkspace: vi.fn(), list: vi.fn() },
}));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { ecosystemsApi } from "@adh-sdk/data/ecosystems";
import { gamesBasePath, warmGames } from "./warm";

const client = getToolkitQueryClient();
const ctx = (defaultEcosystemId: string | null): WorkspaceWarmContext => ({
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId,
  hubEcosystemId: null,
});
const listKey = resourceListQueryKey("t1", "/acme/games");

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmGames", () => {
  it("writes the workspace's owned ecosystem list under the games base path", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([{ id: "eco-1" }] as never);

    await warmGames(ctx(null));

    expect(gamesBasePath({ slug: "acme" })).toBe("/acme/games");
    expect(client.getQueryData(listKey)).toEqual([{ id: "eco-1" }]);
    expect(ecosystemsApi.listForWorkspace).toHaveBeenCalledWith("acme");
    expect(ecosystemsApi.list).not.toHaveBeenCalled();
  });

  it("keys the list by the host's route root when the context names one", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([{ id: "eco-1" }] as never);

    await warmGames({ ...ctx(null), basePath: "/admin/acme" });

    expect(client.getQueryData(resourceListQueryKey("t1", "/admin/acme/games"))).toEqual([
      { id: "eco-1" },
    ]);
    expect(client.getQueryState(listKey)).toBeUndefined();
  });

  it("never throws when the list fails, and leaves no failed entry behind", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockRejectedValue(new Error("boom"));

    await expect(warmGames(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(listKey)).toBeUndefined();
  });
});
