// @vitest-environment jsdom
//
// The Gamification warmer writes the exact keys the combined pane reads — the realm config and
// catalog items and the event-types list — on the default ecosystem, skips a workspace with no
// default ecosystem, and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/gamification", () => ({
  gamificationApi: { getRealmConfig: vi.fn(), getCatalog: vi.fn(), listEventTypes: vi.fn() },
}));

import {
  resourceItemQueryKey,
  resourceListQueryKey,
  type WorkspaceWarmContext,
} from "@adh-sdk/data";
import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { gamificationApi } from "@adh-sdk/data/gamification";
import {
  REALM_CATALOG_KEY,
  REALM_CONFIG_KEY,
  eventTypesCacheKey,
  loadEventTypes,
  loadRealmCatalog,
  loadRealmConfig,
  warmGamification,
} from "./first-read";

const client = getToolkitQueryClient();
const ctx = (defaultEcosystemId: string | null): WorkspaceWarmContext => ({
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId,
  hubEcosystemId: "eco-hub",
});
const configKey = resourceItemQueryKey("t1", REALM_CONFIG_KEY, "eco-1");
const catalogKey = resourceItemQueryKey("t1", REALM_CATALOG_KEY, "eco-1");
const eventTypesKey = resourceListQueryKey("t1", "realm:eco-1:event-types");

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmGamification", () => {
  it("writes the config, catalog and event types the pane reads, on the default ecosystem", async () => {
    vi.mocked(gamificationApi.getRealmConfig).mockResolvedValue({ skin: "rpg" } as never);
    vi.mocked(gamificationApi.getCatalog).mockResolvedValue({ badges: [] } as never);
    vi.mocked(gamificationApi.listEventTypes).mockResolvedValue([{ id: "et-1" }] as never);

    await warmGamification(ctx("eco-1"));

    expect(eventTypesCacheKey("eco-1")).toBe("realm:eco-1:event-types");
    expect(client.getQueryData(configKey)).toEqual({ skin: "rpg" });
    expect(client.getQueryData(catalogKey)).toEqual({ badges: [] });
    expect(client.getQueryData(eventTypesKey)).toEqual([{ id: "et-1" }]);
    expect(gamificationApi.getRealmConfig).toHaveBeenCalledWith("eco-1");
    expect(gamificationApi.getCatalog).toHaveBeenCalledWith("eco-1");
    expect(gamificationApi.listEventTypes).toHaveBeenCalledWith("eco-1");
  });

  it("does nothing without a default ecosystem", async () => {
    await warmGamification(ctx(null));

    expect(gamificationApi.getRealmConfig).not.toHaveBeenCalled();
    expect(gamificationApi.getCatalog).not.toHaveBeenCalled();
    expect(gamificationApi.listEventTypes).not.toHaveBeenCalled();
    expect(client.getQueryCache().getAll()).toHaveLength(0);
  });

  it("never throws when its loaders fail, and leaves no failed entry behind", async () => {
    vi.mocked(gamificationApi.getRealmConfig).mockRejectedValue(new Error("boom"));
    vi.mocked(gamificationApi.getCatalog).mockRejectedValue(new Error("boom"));
    vi.mocked(gamificationApi.listEventTypes).mockRejectedValue(new Error("boom"));

    await expect(warmGamification(ctx("eco-1"))).resolves.toBeUndefined();
    expect(client.getQueryState(configKey)).toBeUndefined();
    expect(client.getQueryState(catalogKey)).toBeUndefined();
    expect(client.getQueryState(eventTypesKey)).toBeUndefined();
    // A failed guess no user saw is not an incident.
    expect(reportUnexpectedAuthError).not.toHaveBeenCalled();
  });

  it("leaves reporting on for the pane's path: the loaders report by default", async () => {
    vi.mocked(gamificationApi.getRealmConfig).mockRejectedValue(new Error("boom"));
    vi.mocked(gamificationApi.getCatalog).mockRejectedValue(new Error("boom"));
    vi.mocked(gamificationApi.listEventTypes).mockRejectedValue(new Error("boom"));

    await expect(loadRealmConfig("eco-1")).rejects.toThrow("boom");
    await expect(loadRealmCatalog("eco-1")).rejects.toThrow("boom");
    await expect(loadEventTypes("eco-1")).rejects.toThrow();
    expect(reportUnexpectedAuthError).toHaveBeenCalledTimes(3);
  });
});
