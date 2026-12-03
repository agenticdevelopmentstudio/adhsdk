// @vitest-environment jsdom
//
// The idle warmer writes the exact key useUserServices reads — `PERSONA_SERVICES_CACHE_KEY` under
// the data package's `resourceListQueryKey` — and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/personas", () => ({ api: { services: { list: vi.fn() } } }));

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { api } from "@adh-sdk/data/personas";
import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { PERSONA_SERVICES_CACHE_KEY, loadUserServices, warmAiSettings } from "./useUserServices";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const KEY = resourceListQueryKey("t1", PERSONA_SERVICES_CACHE_KEY);

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmAiSettings", () => {
  it("writes the services list under the key useUserServices reads", async () => {
    vi.mocked(api.services.list).mockResolvedValue([{ id: "s1" }] as never);

    await warmAiSettings(ctx);

    expect(client.getQueryData(KEY)).toEqual([{ id: "s1" }]);
  });

  it("never throws when the loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(api.services.list).mockRejectedValue(new Error("boom"));

    await expect(warmAiSettings(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(KEY)).toBeUndefined();
    // A failed guess no user saw is not an incident.
    expect(reportUnexpectedAuthError).not.toHaveBeenCalled();
  });

  it("leaves reporting on for the panes' path: loadUserServices reports by default", async () => {
    vi.mocked(api.services.list).mockRejectedValue(new Error("boom"));

    await expect(loadUserServices()).rejects.toThrow("boom");
    expect(reportUnexpectedAuthError).toHaveBeenCalledTimes(1);
  });
});
