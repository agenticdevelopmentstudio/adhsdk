// @vitest-environment jsdom
//
// The Applications and Users warmers warm the product site first, then write the exact list key
// each pane reads on the default ecosystem; skip a workspace with no default ecosystem; and never
// throw on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/ecosystem-config", () => ({ warmProductSite: vi.fn(async () => {}) }));
vi.mock("./api/applications-prototype", () => ({ applicationsPrototypeApi: { list: vi.fn() } }));
vi.mock("./api/customers", () => ({ ecosystemUsersApi: { list: vi.fn() } }));

import {
  resourceListQueryKey,
  type WorkspaceWarmContext,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { warmProductSite } from "@adh-sdk/ecosystem-config";
import { applicationsPrototypeApi } from "./api/applications-prototype";
import { ecosystemUsersApi } from "./api/customers";
import { warmApplications, warmEcosystemUsers } from "./first-read";

const client = getToolkitQueryClient();
const ctx = (defaultEcosystemId: string | null): WorkspaceWarmContext => ({
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId,
  hubEcosystemId: "eco-hub",
});

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

type Case = {
  name: string;
  warm: WorkspaceWarmer;
  loader: () => ReturnType<typeof vi.fn>;
  cacheKey: string;
};

const cases: Case[] = [
  {
    name: "warmApplications",
    warm: warmApplications,
    loader: () => vi.mocked(applicationsPrototypeApi.list),
    cacheKey: "ecosystem:eco-1:applications",
  },
  {
    name: "warmEcosystemUsers",
    warm: warmEcosystemUsers,
    loader: () => vi.mocked(ecosystemUsersApi.list),
    cacheKey: "ecosystem:eco-1:users",
  },
];

describe.each(cases)("$name", ({ warm, loader, cacheKey }) => {
  it("warms the product site, then writes the list the pane reads, on the default ecosystem", async () => {
    loader().mockResolvedValue([{ id: "row-1" }]);

    await warm(ctx("eco-1"));

    expect(warmProductSite).toHaveBeenCalledWith(expect.objectContaining({ defaultEcosystemId: "eco-1" }));
    expect(client.getQueryData(resourceListQueryKey("t1", cacheKey))).toEqual([{ id: "row-1" }]);
    expect(loader()).toHaveBeenCalledWith("eco-1");
  });

  it("does nothing without a default ecosystem", async () => {
    await warm(ctx(null));

    expect(warmProductSite).not.toHaveBeenCalled();
    expect(loader()).not.toHaveBeenCalled();
    expect(client.getQueryCache().getAll()).toHaveLength(0);
  });

  it("never throws when the list fails, and leaves no failed entry behind", async () => {
    loader().mockRejectedValue(new Error("boom"));

    await expect(warm(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(resourceListQueryKey("t1", cacheKey))).toBeUndefined();
  });
});
