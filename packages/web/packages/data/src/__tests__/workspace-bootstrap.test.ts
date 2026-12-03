// The workspace bootstrap client (workspace-bootstrap.ts): the one GET, the wire-to-camelCase
// mapping, and the key builders a caller seeds from it — which must stay byte-identical to the
// keys the hooks read, or a seed lands in an entry nobody reads.
import { beforeEach, describe, expect, it } from "vitest";
import { fetchWorkspaceBootstrap, type WorkspaceBootstrapWire } from "../workspace-bootstrap";
import { ecosystemFeatureKeys } from "../ecosystems/ecosystem-features";
import { workspaceDefaultEcosystemKey } from "../ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "../ecosystems/use-workspace-hub-ecosystem";
import { fetchMock, initAt, installFetch, pathAt, respondOnce, urlAt } from "./v1-fetch";

beforeEach(() => {
  installFetch();
});

const full: WorkspaceBootstrapWire = {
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

describe("fetchWorkspaceBootstrap", () => {
  it("GETs the encoded slug's bootstrap", async () => {
    respondOnce(full);
    await fetchWorkspaceBootstrap("a b");
    expect(pathAt(0)).toBe("/api/v1/workspaces/a%20b/bootstrap");
    expect((fetchMock.mock.calls[0]![1] as RequestInit | undefined)?.method ?? "GET").toBe("GET");
    // request-no-extras: no query string (an `expand[]` would turn an id into an object) and no
    // body — the method check above passes with no method set, so it does not cover these.
    expect(urlAt(0)).not.toContain("?");
    expect(new URL(urlAt(0), "http://x").search).toBe("");
    expect(initAt(0).body).toBeUndefined();
  });

  it("maps every field to the shape the hooks cache", async () => {
    respondOnce(full);
    const b = await fetchWorkspaceBootstrap("acme");
    expect(b.workspace).toEqual({
      slug: "acme",
      name: "Acme",
      type: "organization",
      defaultEcosystemId: "eco-1",
      hubEcosystemId: "hub-1",
    });
    expect(b.workspaces.map((w) => [w.slug, w.defaultEcosystemId, w.hubEcosystemId])).toEqual([
      ["me", "eco-0", null],
      ["acme", "eco-1", "hub-1"],
    ]);
    expect(b.prefs).toEqual({ slug: "acme" });
    expect(b.defaultEcosystem).toEqual({ id: "eco-1", canManage: false });
    expect(b.hubEcosystemId).toBe("hub-1");
    expect(b.features).toEqual([
      {
        featureKey: "storage",
        state: "active",
        provisionedAt: "2026-01-01T00:00:00.000Z",
        provisionedBy: "u-1",
        updatedAt: new Date(0).toISOString(),
      },
    ]);
    expect(b.unavailableFeatures).toEqual([{ key: "organizations", reason: "Not here." }]);
    expect(b.catalog).toEqual([
      { key: "storage", label: "Storage", description: "Files.", subscriptionTier: "Free", featureSite: true },
    ]);
  });

  it("maps a feature row with no provisioned_by to provisionedBy null, never undefined", async () => {
    respondOnce({
      ...full,
      features: [{ feature_key: "notes", state: "active", provisioned_at: "2026-01-02T00:00:00.000Z", updated: 0 }],
    });
    const b = await fetchWorkspaceBootstrap("acme");
    expect(b.features).toEqual([
      {
        featureKey: "notes",
        state: "active",
        provisionedAt: "2026-01-02T00:00:00.000Z",
        provisionedBy: null,
        updatedAt: new Date(0).toISOString(),
      },
    ]);
    expect(b.features![0]!.provisionedBy).toBeNull();
  });

  it("keeps the nulls a caller must not seed from", async () => {
    respondOnce({
      ...full,
      prefs: {},
      default_ecosystem: null,
      hub_ecosystem_id: null,
      features: null,
      unavailable_features: null,
    });
    const b = await fetchWorkspaceBootstrap("acme");
    expect(b.prefs).toEqual({});
    expect(b.defaultEcosystem).toBeNull();
    expect(b.hubEcosystemId).toBeNull();
    expect(b.features).toBeNull();
    expect(b.unavailableFeatures).toBeNull();
  });
});

describe("the exported key builders", () => {
  it("are the keys the feature hooks read", () => {
    expect(ecosystemFeatureKeys.catalog).toEqual(["eco-features", "catalog"]);
    expect(ecosystemFeatureKeys.provisioned("eco-1")).toEqual(["eco-features", "eco-1"]);
    expect(ecosystemFeatureKeys.availability("eco-1")).toEqual(["eco-features", "eco-1", "availability"]);
  });

  it("are the keys the workspace ecosystem hooks read", () => {
    expect(workspaceDefaultEcosystemKey("t-1", "acme")).toEqual(["workspace-default-ecosystem", "t-1", "acme"]);
    expect(workspaceDefaultEcosystemKey("t-1", undefined)).toEqual(["workspace-default-ecosystem", "t-1", null]);
    expect(workspaceHubEcosystemKey(null, "acme")).toEqual(["workspace-hub-ecosystem", null, "acme"]);
    expect(workspaceHubEcosystemKey("t-1", undefined)).toEqual(["workspace-hub-ecosystem", "t-1", null]);
  });
});
