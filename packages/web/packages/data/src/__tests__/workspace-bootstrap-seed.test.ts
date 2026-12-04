// The workspace bootstrap's seed and early start (workspace-bootstrap-seed.ts): every field lands in
// the key its hook reads, in the shape that hook's queryFn returns; a fresher entry is left alone; a
// null seeds nothing; and the start shares one request, never throws, and files a `~home` answer
// under the slug it resolved to.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { QueryClient } from "@tanstack/react-query";
import {
  HOME_WORKSPACE,
  seedWorkspaceBootstrap,
  startWorkspaceBootstrap,
  workspaceBootstrapKey,
  writeWorkspaceBootstrap,
} from "../workspace-bootstrap-seed";
import { toWorkspaceBootstrap, type WorkspaceBootstrapWire } from "../workspace-bootstrap";
import { ecosystemFeatureKeys } from "../ecosystems/ecosystem-features";
import { workspaceDefaultEcosystemKey } from "../ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "../ecosystems/use-workspace-hub-ecosystem";
import { resourceItemQueryKey } from "../use-resource-item";
import { WORKSPACE_ROWS_QUERY_KEY } from "../workspaces";
import { WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID } from "../workspace-prefs";
import { getToolkitQueryClient } from "../query";
import { fetchMock, installFetch, pathAt, respondOnce } from "./v1-fetch";

const base64url = (json: string) =>
  btoa(json).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const tokenFor = (id: string, sub?: string) =>
  `x.${base64url(JSON.stringify(sub === undefined ? { ecosystem_id: id } : { ecosystem_id: id, sub }))}.y`;
const signInAs = (tenant: string, sub?: string) =>
  localStorage.setItem("auth_tokens", JSON.stringify({ accessToken: tokenFor(tenant, sub) }));

const wire: WorkspaceBootstrapWire = {
  workspace: { slug: "acme", name: "Acme", type: "organization", default_ecosystem_id: "eco-1", hub_ecosystem_id: "hub-1" },
  workspaces: [
    { slug: "me", name: "Me", type: "individual", default_ecosystem_id: "eco-0", hub_ecosystem_id: null },
    { slug: "acme", name: "Acme", type: "organization", default_ecosystem_id: "eco-1", hub_ecosystem_id: "hub-1" },
  ],
  prefs: { slug: "acme" },
  default_ecosystem: { id: "eco-1", can_manage: false },
  hub_ecosystem_id: "hub-1",
  features: [
    { feature_key: "storage", state: "active", provisioned_at: "2026-01-01T00:00:00.000Z", provisioned_by: "u-1", updated: 0 },
  ],
  unavailable_features: [{ key: "organizations", reason: "Not here." }],
  catalog: [
    { key: "storage", label: "Storage", description: "Files.", subscription_tier: "Free", feature_site: true },
  ],
};
const b = toWorkspaceBootstrap(wire);

const T = "t-1";
const keys = {
  rows: WORKSPACE_ROWS_QUERY_KEY,
  prefs: resourceItemQueryKey(T, WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID),
  defaultEco: workspaceDefaultEcosystemKey(T, "acme"),
  hubEco: workspaceHubEcosystemKey(T, "acme"),
  provisioned: ecosystemFeatureKeys.provisioned("eco-1"),
  availability: ecosystemFeatureKeys.availability("eco-1"),
  catalog: ecosystemFeatureKeys.catalog,
};

describe("seedWorkspaceBootstrap", () => {
  beforeEach(() => {
    signInAs(T);
  });
  afterEach(() => {
    localStorage.clear();
  });

  it("workspace-bootstrap-016 writes every key its hook reads, in that hook's shape, stamped startedAt", () => {
    const client = new QueryClient();
    seedWorkspaceBootstrap(client, T, b, 1_000);
    // useWorkspaces caches workspacesApi.listAll()'s bare rows: no ecosystem ids.
    expect(client.getQueryData(keys.rows)).toEqual([
      { slug: "me", name: "Me", type: "individual" },
      { slug: "acme", name: "Acme", type: "organization" },
    ]);
    expect(client.getQueryData(keys.prefs)).toEqual({ slug: "acme" });
    expect(client.getQueryData(keys.defaultEco)).toEqual({ id: "eco-1", canManage: false });
    expect(client.getQueryData(keys.hubEco)).toBe("hub-1");
    expect(client.getQueryData(keys.provisioned)).toEqual(b.features);
    expect(client.getQueryData(keys.availability)).toEqual([{ key: "organizations", reason: "Not here." }]);
    expect(client.getQueryData(keys.catalog)).toEqual(b.catalog);
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)?.dataUpdatedAt).toBe(1_000);
    }
  });

  it("workspace-bootstrap-017 leaves a key written at or after startedAt alone, and overwrites an older one", () => {
    const client = new QueryClient();
    client.setQueryData(keys.prefs, { slug: "picked-meanwhile" }, { updatedAt: 2_000 });
    client.setQueryData(keys.hubEco, "old-hub", { updatedAt: 500 });
    seedWorkspaceBootstrap(client, T, b, 1_000);
    expect(client.getQueryData(keys.prefs)).toEqual({ slug: "picked-meanwhile" });
    expect(client.getQueryState(keys.prefs)?.dataUpdatedAt).toBe(2_000);
    expect(client.getQueryData(keys.hubEco)).toBe("hub-1");
    expect(client.getQueryState(keys.hubEco)?.dataUpdatedAt).toBe(1_000);
  });

  it("workspace-bootstrap-018 seeds nothing from a null features or unavailableFeatures", () => {
    const client = new QueryClient();
    seedWorkspaceBootstrap(client, T, { ...b, features: null, unavailableFeatures: null }, 1_000);
    expect(client.getQueryState(keys.provisioned)).toBeUndefined();
    expect(client.getQueryState(keys.availability)).toBeUndefined();
    expect(client.getQueryData(keys.catalog)).toEqual(b.catalog);
  });

  it("workspace-bootstrap-019 with no default ecosystem seeds no feature key and no catalog", () => {
    const client = new QueryClient();
    seedWorkspaceBootstrap(client, T, { ...b, defaultEcosystem: null }, 1_000);
    expect(client.getQueryData(keys.defaultEco)).toBeNull();
    expect(client.getQueryState(keys.defaultEco)?.dataUpdatedAt).toBe(1_000);
    expect(client.getQueryState(keys.provisioned)).toBeUndefined();
    expect(client.getQueryState(keys.availability)).toBeUndefined();
    expect(client.getQueryState(keys.catalog)).toBeUndefined();
  });

  it("workspace-bootstrap-024 writes nothing, to any key, when the current session's tenant is not the one it was started for", () => {
    signInAs("t-other");
    const client = new QueryClient();
    seedWorkspaceBootstrap(client, T, b, 1_000);
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)).toBeUndefined();
    }
  });

  it("workspace-bootstrap-025 given a subject, writes nothing when the current token's subject differs, and seeds when it matches", () => {
    signInAs(T, "user-b");
    const client = new QueryClient();
    seedWorkspaceBootstrap(client, T, b, 1_000, "user-a");
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)).toBeUndefined();
    }
    seedWorkspaceBootstrap(client, T, b, 1_000, "user-b");
    expect(client.getQueryData(keys.rows)).toEqual([
      { slug: "me", name: "Me", type: "individual" },
      { slug: "acme", name: "Acme", type: "organization" },
    ]);
  });
});

describe("startWorkspaceBootstrap", () => {
  beforeEach(() => {
    installFetch();
  });
  afterEach(() => {
    getToolkitQueryClient().clear();
    localStorage.clear();
  });

  it("workspace-bootstrap-020 shares one request between two concurrent calls, and seeds the toolkit client", async () => {
    signInAs(T);
    respondOnce(wire);
    const [one, two] = await Promise.all([startWorkspaceBootstrap("acme"), startWorkspaceBootstrap("acme")]);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(pathAt(0)).toBe("/api/v1/workspaces/acme/bootstrap");
    expect(one).toEqual(b);
    expect(two).toEqual(b);
    expect(getToolkitQueryClient().getQueryData(keys.hubEco)).toBe("hub-1");
  });

  it("workspace-bootstrap-021 resolves null on a failure, after one request", async () => {
    signInAs(T);
    respondOnce({ error: { message: "boom" } }, 500);
    await expect(startWorkspaceBootstrap("acme")).resolves.toBeNull();
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(getToolkitQueryClient().getQueryState(keys.hubEco)).toBeUndefined();
  });

  it("workspace-bootstrap-022 files a ~home answer under the slug it resolved to as well", async () => {
    signInAs(T);
    respondOnce(wire);
    const got = await startWorkspaceBootstrap(HOME_WORKSPACE);
    expect(pathAt(0)).toBe("/api/v1/workspaces/~home/bootstrap");
    const client = getToolkitQueryClient();
    expect(client.getQueryData(workspaceBootstrapKey(T, HOME_WORKSPACE))).toEqual(got);
    expect(client.getQueryData(workspaceBootstrapKey(T, "acme"))).toEqual(got);
    // …so a later call for the resolved slug is answered from cache.
    await expect(startWorkspaceBootstrap("acme")).resolves.toEqual(got);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("workspace-bootstrap-023 resolves null without a request when there is no access token", async () => {
    await expect(startWorkspaceBootstrap("acme")).resolves.toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("workspace-bootstrap-026 an answer that lands after another account signed in seeds nothing and resolves null", async () => {
    signInAs(T, "user-a");
    let answer!: (r: unknown) => void;
    fetchMock.mockImplementationOnce(() => new Promise((r) => (answer = r)));
    const started = startWorkspaceBootstrap("acme");
    await vi.waitFor(() => expect(fetchMock).toHaveBeenCalledTimes(1));
    // User A signs out and user B, in the same tenant, signs in before A's request resolves.
    signInAs(T, "user-b");
    answer({ ok: true, status: 200, json: async () => wire, text: async () => JSON.stringify(wire) });
    await expect(started).resolves.toBeNull();
    const client = getToolkitQueryClient();
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)).toBeUndefined();
    }
    expect(client.getQueryData(workspaceBootstrapKey(T, "acme"))).toBeUndefined();
  });
});

describe("writeWorkspaceBootstrap", () => {
  afterEach(() => {
    localStorage.clear();
  });

  it("writes every key with NO session check, plus the answer under its slug's bootstrap key", () => {
    // Nobody signed in: seedWorkspaceBootstrap would write nothing, this writes everything.
    const client = new QueryClient();
    writeWorkspaceBootstrap(client, T, b, 1_000);
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)?.dataUpdatedAt).toBe(1_000);
    }
    expect(client.getQueryData(workspaceBootstrapKey(T, "acme"))).toEqual(b);
  });

  it("leaves an entry at least as new as startedAt alone", () => {
    const client = new QueryClient();
    client.setQueryData(keys.hubEco, "newer", { updatedAt: 2_000 });
    writeWorkspaceBootstrap(client, T, b, 1_000);
    expect(client.getQueryData(keys.hubEco)).toBe("newer");
  });

  it("also files the answer and the per-slug ecosystem keys under a requested slug that differs", () => {
    const client = new QueryClient();
    writeWorkspaceBootstrap(client, T, b, 1_000, "Acme");
    expect(client.getQueryData(workspaceBootstrapKey(T, "Acme"))).toEqual(b);
    expect(client.getQueryData(workspaceDefaultEcosystemKey(T, "Acme"))).toEqual({ id: "eco-1", canManage: false });
    expect(client.getQueryData(workspaceHubEcosystemKey(T, "Acme"))).toBe("hub-1");
    // The resolved slug's keys are written as before.
    expect(client.getQueryData(workspaceBootstrapKey(T, "acme"))).toEqual(b);
    expect(client.getQueryData(keys.hubEco)).toBe("hub-1");
  });

  it("files only the answer under the home selector, and nothing extra for the same slug", () => {
    const client = new QueryClient();
    writeWorkspaceBootstrap(client, T, b, 1_000, HOME_WORKSPACE);
    expect(client.getQueryData(workspaceBootstrapKey(T, HOME_WORKSPACE))).toEqual(b);
    expect(client.getQueryState(workspaceDefaultEcosystemKey(T, HOME_WORKSPACE))).toBeUndefined();
    expect(client.getQueryState(workspaceHubEcosystemKey(T, HOME_WORKSPACE))).toBeUndefined();
    const same = new QueryClient();
    writeWorkspaceBootstrap(same, T, b, 1_000, "acme");
    expect(same.getQueryCache().getAll()).toHaveLength(Object.keys(keys).length + 1);
  });
});
