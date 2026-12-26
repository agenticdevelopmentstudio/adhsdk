// The Personas section's first reads — the persona list, plus the services list its editor's
// picker shares with ai-settings — as one definition each, so PersonasSection and the idle warmer
// read the same keys and loaders. (dry)

import {
  prefetchQueryQuietly,
  readTokenSubject,
  type FirstReadQuery,
  type WorkspaceWarmer,
} from "@adh-sdk/data";
import {
  api,
  type Persona,
  type RunnablePersona,
  type RunnablePersonaDetail,
} from "@adh-sdk/data/personas";
import { warmAiSettings } from "@adh-sdk/ai-settings";

/**
 * The persona list. The key carries the signed-in principal (the access token's `sub`): the shared
 * cache outlives an identity change, so an unscoped key could serve the PREVIOUS account's personas
 * as fresh. `workspaceSlug` scopes the list to a workspace.
 */
export function personasListQuery(
  tenant: string | null,
  workspaceSlug: string | undefined,
): FirstReadQuery<Persona[], readonly ["personas", string | null, string | null]> {
  return {
    queryKey: ["personas", tenant, workspaceSlug ?? null] as const,
    queryFn: (): Promise<Persona[]> => api.personas.list({ workspace: workspaceSlug }),
  };
}

/**
 * The personas the caller runs and does not control, which the list above never holds. Its own key
 * under the same `personas` prefix, so whatever invalidates the list re-reads both.
 */
export function runnablePersonasQuery(
  tenant: string | null,
  workspaceSlug: string | undefined,
): FirstReadQuery<
  RunnablePersona[],
  readonly ["personas", string | null, string | null, "runnable"]
> {
  return {
    queryKey: ["personas", tenant, workspaceSlug ?? null, "runnable"] as const,
    queryFn: (): Promise<RunnablePersona[]> => api.personas.runnable({ workspace: workspaceSlug }),
  };
}

/** One of them, opened: also what it is told. Under the same `personas` prefix, and read on opening. */
export function runnablePersonaQuery(
  tenant: string | null,
  id: string,
): FirstReadQuery<
  RunnablePersonaDetail,
  readonly ["personas", string | null, "runnable-one", string]
> {
  return {
    queryKey: ["personas", tenant, "runnable-one", id] as const,
    queryFn: (): Promise<RunnablePersonaDetail> => api.personas.runnableOne(id),
  };
}

/**
 * Idle warmer for the personas rail item: the two persona lists (under the principal read now, as the
 * section reads it at render) and the services list the section reads through `useUserServices`.
 * Never throws; a failed list leaves no entry behind for the section to paint as an error.
 */
export const warmPersonas: WorkspaceWarmer = async (ctx) => {
  const { client, slug } = ctx;
  await Promise.all([
    prefetchQueryQuietly(client, personasListQuery(readTokenSubject(), slug)),
    prefetchQueryQuietly(client, runnablePersonasQuery(readTokenSubject(), slug)),
    warmAiSettings(ctx),
  ]);
};
