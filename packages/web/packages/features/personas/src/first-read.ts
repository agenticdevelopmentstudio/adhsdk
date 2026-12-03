// The Personas section's first reads — the persona list, plus the services list its editor's
// picker shares with ai-settings — as one definition each, so PersonasSection and the idle warmer
// read the same keys and loaders. (dry)

import { readTokenSubject, type WorkspaceWarmer } from "@adh-sdk/data";
import { api, type Persona } from "@adh-sdk/data/personas";
import { warmAiSettings } from "@adh-sdk/ai-settings";

/**
 * The persona list. The key carries the signed-in principal (the access token's `sub`): the shared
 * cache outlives an identity change, so an unscoped key could serve the PREVIOUS account's personas
 * as fresh. `workspaceSlug` scopes the list to a workspace.
 */
export function personasListQuery(tenant: string | null, workspaceSlug: string | undefined) {
  return {
    queryKey: ["personas", tenant, workspaceSlug ?? null] as const,
    queryFn: (): Promise<Persona[]> => api.personas.list({ workspace: workspaceSlug }),
  };
}

/**
 * Idle warmer for the personas rail item: the persona list (under the principal read now, as the
 * section reads it at render) and the services list the section reads through `useUserServices`.
 * Never throws; a failed list leaves no entry behind for the section to paint as an error.
 */
export const warmPersonas: WorkspaceWarmer = async (ctx) => {
  const { client, slug } = ctx;
  const query = personasListQuery(readTokenSubject(), slug);
  await Promise.all([
    client.fetchQuery(query).then(
      () => {},
      () => {
        if (client.getQueryState(query.queryKey)?.status === "error") {
          client.removeQueries({ queryKey: query.queryKey, exact: true });
        }
      },
    ),
    warmAiSettings(ctx),
  ]);
};
