// The Ecosystems feature's list read — its cache key and loader — in one place, so the feature
// and an idle warmer read the same definition and cannot drift apart. (dry)

import { ecosystemsApi, type Ecosystem } from "@adh-sdk/data/ecosystems";

/**
 * The ecosystem list's cache key: the feature's URL base itself, WORKSPACE INCLUDED, so switching
 * workspace re-scopes the whole rail. Spelled as a function so every reader names the same rule.
 */
export function ecosystemsListKey(basePath: string): string {
  return basePath;
}

/**
 * The ecosystem list. `listFirst` with a workspace reads that workspace's OWNED ecosystems
 * (`listForWorkspace` — ownership, never the admin-widened set); otherwise the caller's
 * manageable set.
 */
export function loadEcosystemsList(
  listFirst: boolean,
  workspaceSlug: string | undefined,
): Promise<Ecosystem[]> {
  return listFirst && workspaceSlug != null
    ? ecosystemsApi.listForWorkspace(workspaceSlug)
    : ecosystemsApi.list();
}
