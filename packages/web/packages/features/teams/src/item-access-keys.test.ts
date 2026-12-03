// Pins `@adh-sdk/data`'s workspace change table to the cache keys `ItemAccessPanel` reads through.
// data names their prefixes as strings because it may not import this package, so a rename here
// would leave an `access` change invalidating entries no one reads; this test is what notices.
import { describe, expect, it } from "vitest";
import {
  WORKSPACE_CHANGE_FEATURE_KEYS,
  invalidateWorkspaceChanges,
  resourceItemQueryKey,
} from "@adh-sdk/data";
import { QueryClient } from "@adh-sdk/data/query";
import { effectiveAccessCacheKey, itemAccessCacheKey } from "./item-access-keys";

const ctx = { tenantId: "t1", slug: "acme", ecosystemIds: [] as string[] };

const snapshot = resourceItemQueryKey("t1", itemAccessCacheKey("acme", "projects"), "p1");
const effective = resourceItemQueryKey(
  "t1",
  effectiveAccessCacheKey("acme", "projects", "p1"),
  "customer:u1",
);
const otherWorkspace = resourceItemQueryKey("t1", itemAccessCacheKey("acme2", "projects"), "p1");
const otherTenant = resourceItemQueryKey("t2", itemAccessCacheKey("acme", "projects"), "p1");

function seeded(): QueryClient {
  const client = new QueryClient();
  for (const key of [snapshot, effective, otherWorkspace, otherTenant]) {
    client.setQueryData(key, {});
  }
  return client;
}

const invalidated = (client: QueryClient, key: readonly unknown[]) =>
  client.getQueryState(key)?.isInvalidated;

describe("the item-access keys the workspace change stream invalidates", () => {
  it("each builder starts with the prefix the table names", () => {
    expect(
      itemAccessCacheKey("acme", "projects").startsWith(
        WORKSPACE_CHANGE_FEATURE_KEYS.itemAccess("acme"),
      ),
    ).toBe(true);
    expect(
      effectiveAccessCacheKey("acme", "projects", "p1").startsWith(
        WORKSPACE_CHANGE_FEATURE_KEYS.effectiveAccess("acme"),
      ),
    ).toBe(true);
  });

  it("an `access` change invalidates this workspace's snapshot and explanations only", async () => {
    const client = seeded();
    invalidateWorkspaceChanges(client, ["access"], ctx);
    await Promise.resolve();
    expect(invalidated(client, snapshot)).toBe(true);
    expect(invalidated(client, effective)).toBe(true);
    expect(invalidated(client, otherWorkspace)).toBe(false);
    expect(invalidated(client, otherTenant)).toBe(false);
  });

  it("a `members` change leaves them alone", async () => {
    const client = seeded();
    invalidateWorkspaceChanges(client, ["members"], ctx);
    await Promise.resolve();
    expect(invalidated(client, snapshot)).toBe(false);
  });
});
