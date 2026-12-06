// @vitest-environment jsdom
//
// The ecosystem-config warmers write the exact keys the panes read — the product site first, then
// each topic's own first read, on the default ecosystem — skip a workspace with no default
// ecosystem, and never throw on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

// The clients are replaced; the rest of the module (the cache keys `first-read.ts` builds its
// queries from) is the real one.
vi.mock("@adh-sdk/data/ecosystem-config", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@adh-sdk/data/ecosystem-config")>()),
  clientAuthApi: { ecosystem: vi.fn() },
  ecosystemFeatureFlagsApi: { get: vi.fn() },
  ecosystemServerBagsApi: { get: vi.fn() },
  syncTablesApi: { get: vi.fn(), setOverride: vi.fn(), clearOverride: vi.fn() },
}));
vi.mock("@adh-sdk/data/product-sites", () => ({
  PRODUCT_SITE_KEY: (ecosystemId: string) => ["product-sites", ecosystemId] as const,
  productSiteApi: { get: vi.fn() },
}));

import {
  resourceItemQueryKey,
  type WorkspaceWarmContext,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import {
  clientAuthApi,
  ecosystemFeatureFlagsApi,
  ecosystemServerBagsApi,
  syncTablesApi,
} from "@adh-sdk/data/ecosystem-config";
import { productSiteApi } from "@adh-sdk/data/product-sites";
import {
  ECOSYSTEM_CLIENT_AUTH_KEY,
  syncTablesKey,
  warmClientAuth,
  warmFeatureFlags,
  warmProductSite,
  warmServerBags,
  warmSync,
} from "./first-read";

const client = getToolkitQueryClient();
const ctx = (defaultEcosystemId: string | null): WorkspaceWarmContext => ({
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId,
  hubEcosystemId: "eco-hub",
});
const syncGet = () => syncTablesApi.get;

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("syncTablesKey (4.2.18)", () => {
  it("the sync tables key names no family", () => {
    expect(syncTablesKey.length).toBe(1);
    expect(syncTablesKey("eco-1")).toEqual(["ecosystem-config", "sync-tables", "eco-1"]);
    expect(syncTablesKey("eco-1")).not.toContain("ecosystem");
    expect(syncTablesKey("eco-1")).not.toContain("admin");
    expect(syncTablesKey("eco-1")).not.toEqual(syncTablesKey("eco-2"));
  });
});

describe("warmProductSite", () => {
  it("writes the product site under PRODUCT_SITE_KEY for the default ecosystem", async () => {
    vi.mocked(productSiteApi.get).mockResolvedValue({ handle: "acme" } as never);

    await warmProductSite(ctx("eco-1"));

    expect(client.getQueryData(["product-sites", "eco-1"])).toEqual({ handle: "acme" });
    expect(productSiteApi.get).toHaveBeenCalledWith("eco-1");
  });

  it("does nothing without a default ecosystem", async () => {
    await warmProductSite(ctx(null));
    expect(productSiteApi.get).not.toHaveBeenCalled();
    expect(client.getQueryCache().getAll()).toHaveLength(0);
  });

  it("never throws on a failure (a 404 for a non-product), and leaves nothing behind", async () => {
    vi.mocked(productSiteApi.get).mockRejectedValue(Object.assign(new Error("nf"), { status: 404 }));

    await expect(warmProductSite(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(["product-sites", "eco-1"])).toBeUndefined();
  });
});

type Case = {
  name: string;
  warm: WorkspaceWarmer;
  loader: () => ReturnType<typeof vi.fn>;
  key: readonly unknown[];
};

const cases: Case[] = [
  {
    name: "warmFeatureFlags",
    warm: warmFeatureFlags,
    loader: () => vi.mocked(ecosystemFeatureFlagsApi.get),
    key: ["ecosystem-feature-flags", "eco-1"],
  },
  {
    name: "warmServerBags",
    warm: warmServerBags,
    loader: () => vi.mocked(ecosystemServerBagsApi.get),
    key: ["ecosystem-server-bags", "eco-1"],
  },
  {
    name: "warmSync",
    warm: warmSync,
    loader: () => vi.mocked(syncGet()),
    key: syncTablesKey("eco-1"),
  },
  {
    name: "warmClientAuth",
    warm: warmClientAuth,
    loader: () => vi.mocked(clientAuthApi.ecosystem),
    key: resourceItemQueryKey("t1", ECOSYSTEM_CLIENT_AUTH_KEY, "eco-1"),
  },
];

describe.each(cases)("$name", ({ warm, loader, key }) => {
  it("warms the product site, then writes the key the pane reads, on the default ecosystem", async () => {
    vi.mocked(productSiteApi.get).mockResolvedValue({ handle: "acme" } as never);
    loader().mockResolvedValue({ rows: ["r"] });

    await warm(ctx("eco-1"));

    expect(client.getQueryData(["product-sites", "eco-1"])).toEqual({ handle: "acme" });
    expect(client.getQueryData(key)).toEqual({ rows: ["r"] });
    expect(loader()).toHaveBeenCalledWith("eco-1");
  });

  it("does nothing without a default ecosystem", async () => {
    await warm(ctx(null));

    expect(productSiteApi.get).not.toHaveBeenCalled();
    expect(loader()).not.toHaveBeenCalled();
    expect(client.getQueryCache().getAll()).toHaveLength(0);
  });

  it("never throws when its loaders fail, and leaves no failed entry behind", async () => {
    vi.mocked(productSiteApi.get).mockRejectedValue(new Error("boom"));
    loader().mockRejectedValue(new Error("boom"));

    await expect(warm(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(key)).toBeUndefined();
    expect(client.getQueryState(["product-sites", "eco-1"])).toBeUndefined();
  });
});
