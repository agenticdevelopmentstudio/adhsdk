// @vitest-environment jsdom
//
// The idle warmer writes the exact keys ApiTokensSection and TokensPanel read — the shared
// `apiTokensQuery` / `apiTokenScopesQuery` definitions — and never throws on a failing loader.
import { afterEach, describe, expect, it, vi } from "vitest";
import { QueryClient } from "@tanstack/react-query";

vi.mock("@adh-sdk/data/security", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@adh-sdk/data/security")>();
  return { ...actual, tokensApi: { ...actual.tokensApi, list: vi.fn(), scopes: vi.fn() } };
});

import type { WorkspaceWarmContext } from "@adh-sdk/data";
import { tokensApi } from "@adh-sdk/data/security";
import { apiTokenScopesQuery, apiTokensQuery, warmAuthentication } from "./first-read";

const client = new QueryClient();
const ctx: WorkspaceWarmContext = {
  client,
  tenantId: "t1",
  slug: "acme",
  defaultEcosystemId: null,
  hubEcosystemId: null,
};

afterEach(() => {
  client.clear();
  vi.clearAllMocks();
});

describe("warmAuthentication", () => {
  it("writes the tokens and the scopes under the keys the panes read", async () => {
    vi.mocked(tokensApi.list).mockResolvedValue([{ id: "k1" }] as never);
    vi.mocked(tokensApi.scopes).mockResolvedValue(["read:"]);

    await warmAuthentication(ctx);

    expect(apiTokensQuery.queryKey).toEqual(["api-tokens"]);
    expect(apiTokenScopesQuery.queryKey).toEqual(["api-token-scopes"]);
    expect(client.getQueryData(apiTokensQuery.queryKey)).toEqual([{ id: "k1" }]);
    expect(client.getQueryData(apiTokenScopesQuery.queryKey)).toEqual(["read:"]);
  });

  it("never throws when a loader fails, and leaves no failed entry behind", async () => {
    vi.mocked(tokensApi.list).mockRejectedValue(new Error("boom"));
    vi.mocked(tokensApi.scopes).mockResolvedValue(["read:"]);

    await expect(warmAuthentication(ctx)).resolves.toBeUndefined();
    expect(client.getQueryState(apiTokensQuery.queryKey)).toBeUndefined();
    expect(client.getQueryData(apiTokenScopesQuery.queryKey)).toEqual(["read:"]);
  });
});
