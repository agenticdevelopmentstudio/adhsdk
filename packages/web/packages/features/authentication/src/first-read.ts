// The API tokens reads — the caller's tokens and the scope prefixes that gate minting one — as one
// query definition each, so ApiTokensSection, TokensPanel and the idle warmer read the same keys
// and loaders. (dry)

import type { QueryClient, QueryKey } from "@tanstack/react-query";
import type { WorkspaceWarmer } from "@adh-sdk/data";
import { tokensApi } from "@adh-sdk/data/security";

/** The caller's API tokens. The caller's own, not the workspace's: the key carries no slug. */
export const apiTokensQuery = {
  queryKey: ["api-tokens"] as const,
  queryFn: () => tokensApi.list(),
};

/** The scope prefixes a new token may carry. */
export const apiTokenScopesQuery = {
  queryKey: ["api-token-scopes"] as const,
  queryFn: () => tokensApi.scopes(),
};

/** Fetch one query as a guess: never throws, and a failure leaves no entry for the pane to paint. */
async function fetchQuietly<T>(
  client: QueryClient,
  query: { queryKey: QueryKey; queryFn: () => Promise<T> },
): Promise<void> {
  try {
    await client.fetchQuery(query);
  } catch {
    if (client.getQueryState(query.queryKey)?.status === "error") {
      client.removeQueries({ queryKey: query.queryKey, exact: true });
    }
  }
}

/**
 * Idle warmer for the tokens rail item: the API tokens and their scope prefixes, which the API
 * tokens section reads together. Neither is workspace-scoped, so the slug plays no part. Never throws.
 */
export const warmAuthentication: WorkspaceWarmer = async ({ client }) => {
  await Promise.all([fetchQuietly(client, apiTokensQuery), fetchQuietly(client, apiTokenScopesQuery)]);
};
