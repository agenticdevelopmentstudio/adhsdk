/**
 * The ONE cache entry a persona's special interests live in.
 *
 * Two surfaces read that list and they must agree: `InterestsEditor` (the cards that create, edit
 * and delete them) and `KnowledgeFacet` (the tab strip that opens each one's corpus). A second key
 * for the same rows would mean the editor could save an interest the facet still doesn't offer a
 * tab for — so the key is derived here, in one place, and the editor writes its saves and deletes
 * straight through to it.
 *
 * The persona is a key SEGMENT, which is what removes the stale-response race by construction: a
 * read can only ever land on the entry for the persona it was made for. So is the workspace the read named,
 * since the same persona's list without one holds only what the caller declared.
 */
export function specialInterestsCacheKey(personaId: string | null, workspaceSlug?: string): string {
  return `persona:${personaId ?? ""}:special-interests${workspaceSlug ? `:${workspaceSlug}` : ""}`;
}

/** The cache a persona's tool catalog lives in, one entry per persona (`<name>:<personaId>`). */
export const PERSONA_TOOLS_CACHE = "persona-tools";

/**
 * The entry of one persona's tool catalog. `AbilitiesPanel` shows and changes it, the pane of an interest's
 * documents reads it, and declaring or removing an interest can change it on the server, so the editor of
 * the interests marks it stale.
 */
export function personaToolsCacheKey(personaId: string): string {
  return `${PERSONA_TOOLS_CACHE}:${personaId}`;
}
