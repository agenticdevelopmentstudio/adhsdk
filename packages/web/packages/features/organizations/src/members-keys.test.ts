// Pins `@adh-sdk/data`'s workspace change table to the keys the Members roster builds. data names
// these keys as strings because it may not import this package, so a rename here would leave the
// change stream invalidating keys no one reads; this test is what notices.
import { describe, expect, it } from "vitest";
import { QueryClient } from "@tanstack/react-query";
import { WORKSPACE_CHANGE_FEATURE_KEYS, invalidateWorkspaceChanges } from "@adh-sdk/data";
import {
  workspaceAssignmentsQueryKey,
  workspaceMembersQueryKey,
  workspaceRolesQueryKey,
} from "./members-keys";

const ctx = { tenantId: "t1", slug: "acme", ecosystemIds: [] as string[] };

function seeded(): QueryClient {
  const client = new QueryClient();
  for (const key of [
    workspaceMembersQueryKey("acme"),
    workspaceRolesQueryKey("acme"),
    workspaceAssignmentsQueryKey("acme"),
    workspaceMembersQueryKey("other"),
  ]) {
    client.setQueryData(key, []);
  }
  return client;
}

const invalidated = (client: QueryClient, key: readonly unknown[]) =>
  client.getQueryState(key)?.isInvalidated;

describe("the Members keys the workspace change stream invalidates", () => {
  it("names the same first elements as the builders", () => {
    expect(workspaceMembersQueryKey("acme")[0]).toBe(WORKSPACE_CHANGE_FEATURE_KEYS.members);
    expect(workspaceRolesQueryKey("acme")[0]).toBe(WORKSPACE_CHANGE_FEATURE_KEYS.roles);
    expect(workspaceAssignmentsQueryKey("acme")[0]).toBe(
      WORKSPACE_CHANGE_FEATURE_KEYS.assignments,
    );
  });

  it("a `members` change invalidates this workspace's roster only", async () => {
    const client = seeded();
    invalidateWorkspaceChanges(client, ["members"], ctx);
    await Promise.resolve();
    expect(invalidated(client, workspaceMembersQueryKey("acme"))).toBe(true);
    expect(invalidated(client, workspaceMembersQueryKey("other"))).toBe(false);
    expect(invalidated(client, workspaceRolesQueryKey("acme"))).toBe(false);
  });

  it("an `access` change invalidates the roles and the assignments", async () => {
    const client = seeded();
    invalidateWorkspaceChanges(client, ["access"], ctx);
    await Promise.resolve();
    expect(invalidated(client, workspaceRolesQueryKey("acme"))).toBe(true);
    expect(invalidated(client, workspaceAssignmentsQueryKey("acme"))).toBe(true);
    expect(invalidated(client, workspaceMembersQueryKey("acme"))).toBe(false);
  });
});
