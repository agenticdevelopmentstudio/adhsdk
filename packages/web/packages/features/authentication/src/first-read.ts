// The API tokens reads — the caller's tokens and the scope prefixes that gate minting one — as one
// query definition each, so ApiTokensSection, TokensPanel and the idle warmer read the same keys
// and loaders. (dry)

import { prefetchQueryQuietly, type WorkspaceWarmer } from "@adh-sdk/data";
import { tokensApi, type ApiToken } from "@adh-sdk/data/security";

/** The caller's API tokens. The caller's own, not the workspace's: the key carries no slug. */
export const apiTokensQuery = {
  queryKey: ["api-tokens"] as const,
  // Annotated: the inferred type names the package-private `security/wire` module (TS2742).
  queryFn: (): Promise<ApiToken[]> => tokensApi.list(),
};

/** The scope prefixes a new token may carry. */
export const apiTokenScopesQuery = {
  queryKey: ["api-token-scopes"] as const,
  queryFn: () => tokensApi.scopes(),
};

/**
 * Idle warmer for the tokens rail item: the API tokens and their scope prefixes, which the API
 * tokens section reads together. Neither is workspace-scoped, so the slug plays no part. Never throws.
 */
export const warmAuthentication: WorkspaceWarmer = async ({ client }) => {
  await Promise.all([prefetchQueryQuietly(client, apiTokensQuery), prefetchQueryQuietly(client, apiTokenScopesQuery)]);
};
