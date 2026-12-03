// Pins `@adh-sdk/data`'s workspace change table to the key the Feature flags pane reads
// (`featureFlagsQuery`). data names it as a string because it may not import this package, so a
// rename here would leave a `flags` change invalidating a key no one reads; this test is what
// notices.
import { describe, expect, it } from "vitest";
import { QueryClient } from "@tanstack/react-query";
import { WORKSPACE_CHANGE_FEATURE_KEYS, invalidateWorkspaceChanges } from "@adh-sdk/data";
import { featureFlagsQuery } from "./first-read";

const ctx = (ecosystemIds: string[]) => ({ tenantId: "t1", slug: "acme", ecosystemIds });

function seeded(): QueryClient {
  const client = new QueryClient();
  client.setQueryData(featureFlagsQuery("eco-1").queryKey, []);
  client.setQueryData(featureFlagsQuery("eco-2").queryKey, []);
  return client;
}

const invalidated = (client: QueryClient, ecosystemId: string) =>
  client.getQueryState(featureFlagsQuery(ecosystemId).queryKey)?.isInvalidated;

describe("the feature-flags key the workspace change stream invalidates", () => {
  it("names the same first element as featureFlagsQuery", () => {
    expect(featureFlagsQuery("eco-1").queryKey[0]).toBe(WORKSPACE_CHANGE_FEATURE_KEYS.featureFlags);
  });

  it("a `flags` change with ids invalidates those ecosystems' flags only", async () => {
    const client = seeded();
    invalidateWorkspaceChanges(client, ["flags"], ctx(["eco-1"]));
    await Promise.resolve();
    expect(invalidated(client, "eco-1")).toBe(true);
    expect(invalidated(client, "eco-2")).toBe(false);
  });

  it("a `flags` change without ids invalidates every ecosystem's flags", async () => {
    const client = seeded();
    invalidateWorkspaceChanges(client, ["flags"], ctx([]));
    await Promise.resolve();
    expect(invalidated(client, "eco-1")).toBe(true);
    expect(invalidated(client, "eco-2")).toBe(true);
  });
});
