// @vitest-environment node
// WorkspaceServerSeed on the SERVER (no window, no token in storage): every key the hooks read is
// in the render's client, under the seed's tenant, and the hooks themselves find it.
import { renderToString } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { ToolkitQueryProvider, useToolkitQueryClient } from "../query";
import { useTenantId } from "../tenant";
import { WorkspaceServerSeed, useServerSeedWorkspaces, type WorkspaceServerSeedData } from "../workspace-server-seed";
import { workspaceBootstrapKey } from "../workspace-bootstrap-seed";
import type { WorkspaceBootstrapWire } from "../workspace-bootstrap";
import { ecosystemFeatureKeys } from "../ecosystems/ecosystem-features";
import {
  useWorkspaceDefaultEcosystemId,
  workspaceDefaultEcosystemKey,
} from "../ecosystems/use-workspace-default-ecosystem";
import { workspaceHubEcosystemKey } from "../ecosystems/use-workspace-hub-ecosystem";
import { resourceItemQueryKey } from "../use-resource-item";
import { useWorkspaces } from "../use-workspaces";
import { WORKSPACE_ROWS_QUERY_KEY } from "../workspaces";
import { WORKSPACE_PREFS_CACHE_KEY, WORKSPACE_PREFS_ID } from "../workspace-prefs";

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

const T = "t-1";
const FETCHED_AT = 1_700_000_000_000;
const seed: WorkspaceServerSeedData = { slug: "acme", wire, tenantId: T, subject: "user-a", fetchedAt: FETCHED_AT };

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

describe("WorkspaceServerSeed on the server", () => {
  it("runs without a window", () => {
    expect(typeof window).toBe("undefined");
  });

  it("writes every key into the render's client, stamped fetchedAt", () => {
    let found: Record<string, number | undefined> = {};
    function Probe() {
      const client = useToolkitQueryClient();
      found = Object.fromEntries(
        Object.entries(keys).map(([name, key]) => [name, client.getQueryState(key)?.dataUpdatedAt]),
      );
      return null;
    }
    renderToString(
      <ToolkitQueryProvider>
        <WorkspaceServerSeed seed={seed}>
          <Probe />
        </WorkspaceServerSeed>
      </ToolkitQueryProvider>,
    );
    for (const name of Object.keys(keys)) expect(found[name]).toBe(FETCHED_AT);
  });

  it("the hooks read the seeded answers under the seed's tenant, and the rows are lent", () => {
    function Readers() {
      const tenant = useTenantId();
      const rows = useWorkspaces({ enabled: false }).data ?? [];
      const lent = useServerSeedWorkspaces() ?? [];
      const eco = useWorkspaceDefaultEcosystemId("acme");
      return (
        <p>{`tenant=${tenant};rows=${rows.map((r) => r.slug).join(",")};lent=${lent.map((r) => r.slug).join(",")};eco=${eco.ecosystemId}:${eco.canManage}`}</p>
      );
    }
    const html = renderToString(
      <ToolkitQueryProvider>
        <WorkspaceServerSeed seed={seed}>
          <Readers />
        </WorkspaceServerSeed>
      </ToolkitQueryProvider>,
    );
    expect(html).toContain("tenant=t-1;rows=me,acme;lent=me,acme;eco=eco-1:false");
  });

  it("files the answer under the slug the request named when the answer resolved to another", () => {
    function Readers() {
      const client = useToolkitQueryClient();
      const eco = useWorkspaceDefaultEcosystemId("Acme");
      const filed = client.getQueryState(workspaceBootstrapKey(T, "Acme"))?.dataUpdatedAt;
      const hub = client.getQueryData(workspaceHubEcosystemKey(T, "Acme"));
      return <p>{`eco=${eco.ecosystemId};hub=${String(hub)};filed=${filed}`}</p>;
    }
    const html = renderToString(
      <ToolkitQueryProvider>
        <WorkspaceServerSeed seed={{ ...seed, slug: "Acme" }}>
          <Readers />
        </WorkspaceServerSeed>
      </ToolkitQueryProvider>,
    );
    expect(html).toContain(`eco=eco-1;hub=hub-1;filed=${FETCHED_AT}`);
  });

  it("never puts the token in the markup: it was never given one", () => {
    const html = renderToString(
      <ToolkitQueryProvider>
        <WorkspaceServerSeed seed={seed}>
          <p>page</p>
        </WorkspaceServerSeed>
      </ToolkitQueryProvider>,
    );
    expect(html).toBe("<p>page</p>");
  });

  it("renders its children bare, writing nothing, when the seed's wire does not map", () => {
    const bad = { ...seed, wire: { ...wire, catalog: undefined } as unknown as WorkspaceBootstrapWire };
    let found: (number | undefined)[] = [];
    function Probe() {
      const client = useToolkitQueryClient();
      found = Object.values(keys).map((key) => client.getQueryState(key)?.dataUpdatedAt);
      return <p>page</p>;
    }
    const html = renderToString(
      <ToolkitQueryProvider>
        <WorkspaceServerSeed seed={bad}>
          <Probe />
        </WorkspaceServerSeed>
      </ToolkitQueryProvider>,
    );
    expect(html).toBe("<p>page</p>");
    expect(found.every((v) => v === undefined)).toBe(true);
  });
});
