// Pins `@adh-sdk/data`'s workspace change table to the route-keyed ecosystem lists. Ecosystems,
// Products and Games each cache the workspace's owned ecosystems under their own route,
// `ecosystemsListKey(workspaceFeaturePath(ctx, <segment>))`; data names the segments as strings
// because it may not import this package, so a change to the key rule here would leave an
// `ecosystems` change invalidating lists no one reads.
import { describe, expect, it } from "vitest";
import { QueryClient } from "@tanstack/react-query";
import {
  WORKSPACE_ECOSYSTEM_LIST_SEGMENTS,
  invalidateWorkspaceChanges,
  resourceListQueryKey,
  workspaceEcosystemListCacheKeys,
  workspaceFeaturePath,
} from "@adh-sdk/data";
import { ecosystemsListKey } from "./first-read";

const ctx = { tenantId: "t1", slug: "acme", ecosystemIds: [] as string[] };

const listKey = (slug: string, segment: string) =>
  resourceListQueryKey("t1", ecosystemsListKey(workspaceFeaturePath({ slug }, segment)));

describe("the ecosystem lists the workspace change stream invalidates", () => {
  it("names the keys the features build, for Ecosystems, Products and Games", () => {
    expect([...WORKSPACE_ECOSYSTEM_LIST_SEGMENTS].sort()).toEqual(["ecosystems", "games", "products"]);
    expect(workspaceEcosystemListCacheKeys("acme")).toEqual(
      WORKSPACE_ECOSYSTEM_LIST_SEGMENTS.map((segment) =>
        ecosystemsListKey(workspaceFeaturePath({ slug: "acme" }, segment)),
      ),
    );
  });

  it("an `ecosystems` change invalidates this workspace's lists only", async () => {
    const client = new QueryClient();
    for (const segment of WORKSPACE_ECOSYSTEM_LIST_SEGMENTS) {
      client.setQueryData(listKey("acme", segment), []);
      client.setQueryData(listKey("other", segment), []);
    }
    invalidateWorkspaceChanges(client, ["ecosystems"], ctx);
    await Promise.resolve();
    for (const segment of WORKSPACE_ECOSYSTEM_LIST_SEGMENTS) {
      expect(client.getQueryState(listKey("acme", segment))?.isInvalidated).toBe(true);
      expect(client.getQueryState(listKey("other", segment))?.isInvalidated).toBe(false);
    }
  });
});
