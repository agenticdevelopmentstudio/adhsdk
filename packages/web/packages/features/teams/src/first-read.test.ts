// @vitest-environment jsdom
//
// The Teams warmer writes the exact keys the pane reads — the slug → ecosystem lookup item, answered
// by the pane's own loader, and the list under the feature's base path — skips the list when the
// lookup resolves no ecosystem, and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/data/teams", () => ({ teamsApi: { list: vi.fn() } }));
vi.mock("@adh-sdk/data/ecosystems", () => ({ ecosystemsApi: { ecosystemIdForSlug: vi.fn() } }));

import {
  resourceItemQueryKey,
  resourceListQueryKey,
  type WorkspaceWarmContext,
} from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { teamsApi } from "@adh-sdk/data/teams";
import { ecosystemsApi } from "@adh-sdk/data/ecosystems";
import { TEAMS_ECOSYSTEM_LOOKUP_KEY, teamsBasePath, warmTeams } from "./first-read";

const client = getToolkitQueryClient();
const ctx = (defaultEcosystemId: string | null): WorkspaceWarmContext => ({
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId,
  hubEcosystemId: null,
});

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmTeams", () => {
  it("runs the pane's lookup, then writes the list the pane reads, scoped to the ecosystem it resolved", async () => {
    vi.mocked(ecosystemsApi.ecosystemIdForSlug).mockResolvedValue("eco-hub");
    vi.mocked(teamsApi.list).mockResolvedValue([{ id: "team-1" }] as never);

    // The bootstrap's default ecosystem is not the lookup's answer here: the lookup's answer wins.
    await warmTeams(ctx("eco-1"));

    expect(ecosystemsApi.ecosystemIdForSlug).toHaveBeenCalledWith("acme");
    expect(
      client.getQueryData(resourceItemQueryKey("t1", TEAMS_ECOSYSTEM_LOOKUP_KEY, "acme")),
    ).toBe("eco-hub");
    expect(client.getQueryData(resourceListQueryKey("t1", "/acme/teams"))).toEqual([
      { id: "team-1" },
    ]);
    expect(teamsBasePath({ slug: "acme" })).toBe("/acme/teams");
    expect(teamsApi.list).toHaveBeenCalledWith("eco-hub");
  });

  it("keys the list by the host's route root when the context names one", async () => {
    vi.mocked(ecosystemsApi.ecosystemIdForSlug).mockResolvedValue("eco-1");
    vi.mocked(teamsApi.list).mockResolvedValue([{ id: "team-1" }] as never);

    await warmTeams({ ...ctx("eco-1"), basePath: "/admin/acme" });

    expect(client.getQueryData(resourceListQueryKey("t1", "/admin/acme/teams"))).toEqual([
      { id: "team-1" },
    ]);
    expect(client.getQueryState(resourceListQueryKey("t1", "/acme/teams"))).toBeUndefined();
  });

  it("warms no list when the lookup resolves no ecosystem", async () => {
    vi.mocked(ecosystemsApi.ecosystemIdForSlug).mockResolvedValue(null);

    await warmTeams(ctx(null));

    expect(teamsApi.list).not.toHaveBeenCalled();
    expect(client.getQueryState(resourceListQueryKey("t1", "/acme/teams"))).toBeUndefined();
  });

  it("warms no list, and leaves no failed lookup behind, when the lookup fails", async () => {
    vi.mocked(ecosystemsApi.ecosystemIdForSlug).mockRejectedValue(new Error("boom"));

    await expect(warmTeams(ctx("eco-1"))).resolves.toBeUndefined();
    expect(teamsApi.list).not.toHaveBeenCalled();
    expect(
      client.getQueryState(resourceItemQueryKey("t1", TEAMS_ECOSYSTEM_LOOKUP_KEY, "acme")),
    ).toBeUndefined();
  });

  it("never throws when the list fails, and leaves no failed entry behind", async () => {
    vi.mocked(ecosystemsApi.ecosystemIdForSlug).mockResolvedValue("eco-1");
    vi.mocked(teamsApi.list).mockRejectedValue(new Error("boom"));

    await expect(warmTeams(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(resourceListQueryKey("t1", "/acme/teams"))).toBeUndefined();
  });
});
