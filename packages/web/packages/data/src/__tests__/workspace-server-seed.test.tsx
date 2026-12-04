// WorkspaceServerSeed in the BROWSER (jsdom): it hydrates the toolkit client for the same user
// only, leaves a newer entry alone, and lends useTenantId the session's tenant. The server half is
// workspace-server-seed.server.test.tsx (node, no window).
/// <reference types="@testing-library/jest-dom/vitest" />
import { render, renderHook } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import type { ReactNode } from "react";
import { getToolkitQueryClient } from "../query";
import { SessionHintContext, useTenantId } from "../tenant";
import { WorkspaceServerSeed, useServerSeedWorkspaces, type WorkspaceServerSeedData } from "../workspace-server-seed";
import { workspaceBootstrapKey } from "../workspace-bootstrap-seed";
import type { WorkspaceBootstrapWire } from "../workspace-bootstrap";
import { ecosystemFeatureKeys } from "../ecosystems/ecosystem-features";
import { workspaceDefaultEcosystemKey } from "../ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "../ecosystems/use-workspace-hub-ecosystem";
import { resourceItemQueryKey } from "../use-resource-item";
import { WORKSPACE_ROWS_QUERY_KEY } from "../workspaces";
import { WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID } from "../workspace-prefs";

const base64url = (json: string) =>
  btoa(json).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const tokenFor = (tenant: string, sub: string) =>
  `x.${base64url(JSON.stringify({ ecosystem_id: tenant, sub }))}.y`;
const signInAs = (tenant: string, sub: string) =>
  localStorage.setItem("auth_tokens", JSON.stringify({ accessToken: tokenFor(tenant, sub) }));

const wire: WorkspaceBootstrapWire = {
  workspace: { slug: "acme", name: "Acme", type: "organization", default_ecosystem_id: "eco-1", hub_ecosystem_id: "hub-1" },
  workspaces: [
    { slug: "me", name: "Me", type: "individual", default_ecosystem_id: "eco-0", hub_ecosystem_id: null },
    { slug: "acme", name: "Acme", type: "organization", default_ecosystem_id: "eco-1", hub_ecosystem_id: "hub-1" },
  ],
  prefs: { slug: "acme" },
  default_ecosystem: { id: "eco-1", can_manage: true },
  hub_ecosystem_id: "hub-1",
  features: [
    { feature_key: "storage", state: "active", provisioned_at: "2026-01-01T00:00:00.000Z", provisioned_by: "u-1", updated: 0 },
  ],
  unavailable_features: [],
  catalog: [
    { key: "storage", label: "Storage", description: "Files.", subscription_tier: "Free", feature_site: true },
  ],
};

const T = "t-1";
const FETCHED_AT = 1_700_000_000_000;
const seed: WorkspaceServerSeedData = { slug: "acme", wire, tenantId: T, subject: "user-a", fetchedAt: FETCHED_AT };
const ROWS = [
  { slug: "me", name: "Me", type: "individual" },
  { slug: "acme", name: "Acme", type: "organization" },
];

const keys = {
  bootstrap: workspaceBootstrapKey(T, "acme"),
  rows: WORKSPACE_ROWS_QUERY_KEY,
  prefs: resourceItemQueryKey(T, WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID),
  defaultEco: workspaceDefaultEcosystemKey(T, "acme"),
  hubEco: workspaceHubEcosystemKey(T, "acme"),
  provisioned: ecosystemFeatureKeys.provisioned("eco-1"),
  availability: ecosystemFeatureKeys.availability("eco-1"),
  catalog: ecosystemFeatureKeys.catalog,
};

function Probe({ onRead }: { onRead: (v: { rows: unknown; tenant: string | null }) => void }) {
  onRead({ rows: useServerSeedWorkspaces(), tenant: useTenantId() });
  return null;
}

afterEach(() => {
  localStorage.clear();
});

describe("WorkspaceServerSeed in the browser", () => {
  it("hydrates every key onto the toolkit client when the stored user is the seed's", () => {
    signInAs(T, "user-a");
    let read: { rows: unknown; tenant: string | null } | undefined;
    render(
      <WorkspaceServerSeed seed={seed}>
        <Probe onRead={(v) => (read = v)} />
      </WorkspaceServerSeed>,
    );
    const client = getToolkitQueryClient();
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)?.dataUpdatedAt).toBe(FETCHED_AT);
    }
    expect(client.getQueryData(keys.rows)).toEqual(ROWS);
    expect(client.getQueryData(keys.defaultEco)).toEqual({ id: "eco-1", canManage: true });
    expect(client.getQueryData(keys.hubEco)).toBe("hub-1");
    expect(read).toEqual({ rows: ROWS, tenant: T });
  });

  it("leaves an existing newer entry alone, and replaces an older one", () => {
    signInAs(T, "user-a");
    const client = getToolkitQueryClient();
    client.setQueryData(keys.rows, [{ slug: "newer", name: "Newer", type: "individual" }], { updatedAt: FETCHED_AT + 1_000 });
    client.setQueryData(keys.hubEco, "older-hub", { updatedAt: FETCHED_AT - 1_000 });
    render(
      <WorkspaceServerSeed seed={seed}>
        <span />
      </WorkspaceServerSeed>,
    );
    expect(client.getQueryData(keys.rows)).toEqual([{ slug: "newer", name: "Newer", type: "individual" }]);
    expect(client.getQueryData(keys.hubEco)).toBe("hub-1");
  });

  it("writes nothing, and lends no hint, when the stored user is not the seed's", () => {
    signInAs("t-2", "user-b");
    let read: { rows: unknown; tenant: string | null } | undefined;
    render(
      <WorkspaceServerSeed seed={seed}>
        <Probe onRead={(v) => (read = v)} />
      </WorkspaceServerSeed>,
    );
    const client = getToolkitQueryClient();
    for (const key of Object.values(keys)) {
      expect(client.getQueryState(key)).toBeUndefined();
    }
    expect(read).toEqual({ rows: null, tenant: "t-2" });
  });

  it("writes nothing when no one is signed in in this tab", () => {
    render(
      <WorkspaceServerSeed seed={seed}>
        <span />
      </WorkspaceServerSeed>,
    );
    expect(getToolkitQueryClient().getQueryState(keys.rows)).toBeUndefined();
  });

  it("renders its children either way", () => {
    signInAs("t-2", "user-b");
    const { getByText } = render(
      <WorkspaceServerSeed seed={seed}>
        <p>inside</p>
      </WorkspaceServerSeed>,
    );
    expect(getByText("inside")).toBeInTheDocument();
  });

  it("renders its children bare, writing nothing, when the seed's wire does not map", () => {
    signInAs(T, "user-a");
    const bad = { ...seed, wire: { ...wire, workspaces: null } as unknown as WorkspaceBootstrapWire };
    let read: { rows: unknown; tenant: string | null } | undefined;
    const { getByText } = render(
      <WorkspaceServerSeed seed={bad}>
        <p>inside</p>
        <Probe onRead={(v) => (read = v)} />
      </WorkspaceServerSeed>,
    );
    expect(getByText("inside")).toBeInTheDocument();
    for (const key of Object.values(keys)) {
      expect(getToolkitQueryClient().getQueryState(key)).toBeUndefined();
    }
    expect(read).toEqual({ rows: null, tenant: T });
  });

  it("stops lending the rows and the tenant once the seed's user signs out, or another signs in", () => {
    signInAs(T, "user-a");
    let read: { rows: unknown; tenant: string | null } | undefined;
    // A fresh element each time, as a host's re-render on a token change produces: React skips a
    // root re-render handed the very same element, so reusing one would never re-run the Probe.
    const tree = () => (
      <WorkspaceServerSeed seed={seed}>
        <Probe onRead={(v) => (read = v)} />
      </WorkspaceServerSeed>
    );
    const { rerender } = render(tree());
    expect(read).toEqual({ rows: ROWS, tenant: T });
    // Sign-out: no token. The seed applied on its first render, but its hint and rows are stale now.
    localStorage.removeItem("auth_tokens");
    rerender(tree());
    expect(read).toEqual({ rows: null, tenant: null });
    // Another user signs in in this tab: their tenant, and none of the seed's rows.
    signInAs("t-2", "user-b");
    rerender(tree());
    expect(read).toEqual({ rows: null, tenant: "t-2" });
  });
});

describe("useTenantId and the session hint", () => {
  const withHint = (tenantId: string | null) =>
    function Wrapper({ children }: { children: ReactNode }) {
      return <SessionHintContext.Provider value={{ tenantId, subject: "user-a" }}>{children}</SessionHintContext.Provider>;
    };

  it("never uses the hint in the browser when storage holds no token (the server test covers the server)", () => {
    const { result } = renderHook(() => useTenantId(), { wrapper: withHint("hinted") });
    expect(result.current).toBeNull();
  });

  it("prefers the token's tenant over the hint", () => {
    signInAs("from-token", "user-a");
    const { result } = renderHook(() => useTenantId(), { wrapper: withHint("hinted") });
    expect(result.current).toBe("from-token");
  });

  it("is null with neither", () => {
    const { result } = renderHook(() => useTenantId());
    expect(result.current).toBeNull();
  });
});
