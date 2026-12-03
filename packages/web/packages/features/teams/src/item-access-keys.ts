// The resource cache keys `ItemAccessPanel` reads an item's access through, built in one place so
// the panel and the workspace change stream agree. `@adh-sdk/data`'s
// `WORKSPACE_CHANGE_FEATURE_KEYS` names their per-workspace prefixes as strings (data may not
// import a feature package), and ./item-access-keys.test.ts pins those strings to these
// builders. (dry)

/** The cache key of an item's access snapshot (its assignments and restriction) in one feature. */
export function itemAccessCacheKey(workspaceSlug: string, feature: string): string {
  return `workspace:${workspaceSlug}:item-access:${feature}`;
}

/** The cache key of one item's effective-access explanations, keyed per subject by item id. */
export function effectiveAccessCacheKey(
  workspaceSlug: string,
  feature: string,
  itemId: string,
): string {
  return `workspace:${workspaceSlug}:effective-access:${feature}:${itemId}`;
}
