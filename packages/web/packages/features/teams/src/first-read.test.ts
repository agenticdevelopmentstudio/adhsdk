// @vitest-environment jsdom
//
// The Teams warmer writes the exact keys the pane reads — the slug → ecosystem lookup item and
// the list under the feature's base path — skips a workspace with no default ecosystem, and never
// throws on a failing loader.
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
  it("writes the lookup item and the list the pane reads, scoped to the default ecosystem", async () => {
    vi.mocked(teamsApi.list).mockResolvedValue([{ id: "team-1" }] as never);

    await warmTeams(ctx("eco-1"));

    expect(
      client.getQueryData(resourceItemQueryKey("t1", TEAMS_ECOSYSTEM_LOOKUP_KEY, "acme")),
    ).toBe("eco-1");
    expect(client.getQueryData(resourceListQueryKey("t1", "/acme/teams"))).toEqual([
      { id: "team-1" },
    ]);
    expect(teamsBasePath("acme")).toBe("/acme/teams");
    expect(teamsApi.list).toHaveBeenCalledWith("eco-1");
    // The lookup is answered from the bootstrap, not asked again.
    expect(ecosystemsApi.ecosystemIdForSlug).not.toHaveBeenCalled();
  });

  it("does nothing when the workspace has no default ecosystem", async () => {
    await warmTeams(ctx(null));

    expect(teamsApi.list).not.toHaveBeenCalled();
    expect(client.getQueryCache().getAll()).toHaveLength(0);
  });

  it("never throws when the list fails, and leaves no failed entry behind", async () => {
    vi.mocked(teamsApi.list).mockRejectedValue(new Error("boom"));

    await expect(warmTeams(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(resourceListQueryKey("t1", "/acme/teams"))).toBeUndefined();
  });
});
