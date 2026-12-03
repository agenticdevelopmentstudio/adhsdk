// @vitest-environment jsdom
//
// The idle warmer writes the exact key OrganizationsFeature reads — the shared
// `organizationsListQuery` definition, `[...ORGANIZATIONS_QUERY_KEY, slug]` — and never throws on
// a failing loader, leaving no failed entry behind.
import { afterEach, describe, expect, it, vi } from "vitest";
import { QueryClient } from "@tanstack/react-query";

vi.mock("@adh-sdk/data/organizations", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/organizations")>();
  return { ...actual, organizationsApi: { ...actual.organizationsApi, list: vi.fn() } };
});

import type { WorkspaceWarmContext } from "@adh-sdk/data";
import { organizationsApi, ORGANIZATIONS_QUERY_KEY } from "@adh-sdk/data/organizations";
import { organizationsListQuery, warmOrganizations } from "./first-read";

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

describe("warmOrganizations", () => {
  it("writes the workspace's list under the key the feature reads", async () => {
    vi.mocked(organizationsApi.list).mockResolvedValue([{ slug: "o1" }] as never);

    await warmOrganizations(ctx);

    expect(organizationsListQuery("acme").queryKey).toEqual([...ORGANIZATIONS_QUERY_KEY, "acme"]);
    expect(client.getQueryData(organizationsListQuery("acme").queryKey)).toEqual([{ slug: "o1" }]);
    expect(organizationsApi.list).toHaveBeenCalledWith("acme");
  });

  it("never throws when the loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(organizationsApi.list).mockRejectedValue(new Error("boom"));

    await expect(warmOrganizations(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(organizationsListQuery("acme").queryKey)).toBeUndefined();
  });
});
