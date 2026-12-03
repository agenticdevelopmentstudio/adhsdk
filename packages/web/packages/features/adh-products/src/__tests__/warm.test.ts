// @vitest-environment jsdom
//
// The idle warmer writes the exact key EcosystemsFeature reads in listFirst mode — built from
// @adh-sdk/ecosystems' own `ecosystemsListKey` and the data package's `resourceListQueryKey` —
// with the workspace's OWNED list, and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/data/ecosystems", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/ecosystems")>();
  return {
    ...actual,
    ecosystemsApi: { ...actual.ecosystemsApi, listForWorkspace: vi.fn(), list: vi.fn() },
  };
});

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { ecosystemsApi } from "@adh-sdk/data/ecosystems";
import { ecosystemsListKey } from "@adh-sdk/ecosystems";
import { warmProducts } from "../warm";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: "eco-default",
  hubEcosystemId: null,
};
const KEY = resourceListQueryKey("t1", ecosystemsListKey("/acme/products"));

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmProducts", () => {
  it("writes the workspace's owned ecosystem list under the hub's products base path", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([{ id: "e1" }] as never);

    await warmProducts(ctx);

    expect(client.getQueryData(KEY)).toEqual([{ id: "e1" }]);
    expect(ecosystemsApi.listForWorkspace).toHaveBeenCalledWith("acme");
    expect(ecosystemsApi.list).not.toHaveBeenCalled();
  });

  it("keys the list by the host's route root when the context names one", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockResolvedValue([{ id: "e1" }] as never);

    await warmProducts({ ...ctx, basePath: "/admin/acme" });

    expect(
      client.getQueryData(resourceListQueryKey("t1", ecosystemsListKey("/admin/acme/products"))),
    ).toEqual([{ id: "e1" }]);
    expect(client.getQueryState(KEY)).toBeUndefined();
  });

  it("never throws when the loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(ecosystemsApi.listForWorkspace).mockRejectedValue(new Error("boom"));

    await expect(warmProducts(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(KEY)).toBeUndefined();
  });
});
