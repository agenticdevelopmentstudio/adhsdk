// @vitest-environment jsdom
//
// The idle warmer writes the exact key PersonasSection reads — the shared `personasListQuery`
// under the current principal — plus the services entry `useUserServices` reads, and never throws
// on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@adh-sdk/auth", () => ({ reportUnexpectedAuthError: vi.fn() }));
vi.mock("@adh-sdk/data/personas", () => ({
  api: { personas: { list: vi.fn(), runnable: vi.fn() }, services: { list: vi.fn() } },
}));
vi.mock("@adh-sdk/data", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data")>();
  return { ...actual, readTokenSubject: () => "user-1" };
});

import { resourceListQueryKey, type WorkspaceWarmContext } from "@adh-sdk/data";
import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { getToolkitQueryClient } from "@adh-sdk/data/query";
import { api } from "@adh-sdk/data/personas";
import { PERSONA_SERVICES_CACHE_KEY } from "@adh-sdk/ai-settings";
import { personasListQuery, runnablePersonasQuery, warmPersonas } from "./first-read";

const client = getToolkitQueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};
const PERSONAS = personasListQuery("user-1", "acme").queryKey;
const RUNNABLE = runnablePersonasQuery("user-1", "acme").queryKey;
const SERVICES = resourceListQueryKey("t1", PERSONA_SERVICES_CACHE_KEY);

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmPersonas", () => {
  it("writes the persona list and the services list under the keys the section reads", async () => {
    vi.mocked(api.personas.list).mockResolvedValue([{ id: "p1" }] as never);
    vi.mocked(api.personas.runnable).mockResolvedValue([{ id: "p2" }] as never);
    vi.mocked(api.services.list).mockResolvedValue([{ id: "s1" }] as never);

    await warmPersonas(ctx);

    expect(PERSONAS).toEqual(["personas", "user-1", "acme"]);
    expect(client.getQueryData(PERSONAS)).toEqual([{ id: "p1" }]);
    expect(client.getQueryData(SERVICES)).toEqual([{ id: "s1" }]);
    // The personas they run and do not control, under a key the list's own prefix invalidates.
    expect(RUNNABLE).toEqual([...PERSONAS, "runnable"]);
    expect(client.getQueryData(RUNNABLE)).toEqual([{ id: "p2" }]);
    expect(api.personas.runnable).toHaveBeenCalledWith({ workspace: "acme" });
    expect(api.personas.list).toHaveBeenCalledWith({ workspace: "acme" });
  });

  it("never throws when a loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(api.personas.list).mockRejectedValue(new Error("boom"));
    vi.mocked(api.personas.runnable).mockRejectedValue(new Error("boom"));
    vi.mocked(api.services.list).mockRejectedValue(new Error("boom"));

    await expect(warmPersonas(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(PERSONAS)).toBeUndefined();
    expect(client.getQueryState(RUNNABLE)).toBeUndefined();
    expect(client.getQueryState(SERVICES)).toBeUndefined();
    // A failed guess no user saw is not an incident (warmAiSettings's included).
    expect(reportUnexpectedAuthError).not.toHaveBeenCalled();
  });
});
