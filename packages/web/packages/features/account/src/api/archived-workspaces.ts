// The caller's ARCHIVED organizations — moved from adh's hub
// (frontend/src/sites/hub/src/api/archived-workspaces.ts). The backing read for
// the Archived section in personal settings. Deliberately separate from
// `./workspaces.ts`: that list is the live switcher feed and must never include
// these.
//
// Request/response shapes below are TRANSCRIBED from the backend rather than
// imported from `@adh-sdk/adh-api-types`, unlike hub's original (which typed
// them as `SuccessBody<'/v1/workspaces', 'get'>`). That package's name starts
// with `@adh-sdk/adh`, which `tools/check_boundaries.py`'s
// `_is_vocabulary` check classifies as the adh VOCABULARY tier — this package is
// MECHANISM tier (see package.json's `comment:tier`) and may never import it. See
// `./auth.ts`'s header for the fuller rationale and the guard evidence.
//
// Fields copied verbatim from `packages/adh-api-types/src/schema.ts` as of this
// move: `components.schemas.ArchivedWorkspace`. Unlike the generated SuccessBody
// helper, this does NOT auto-track a backend schema change.
import { useQuery } from "@tanstack/react-query";
import { listAllV1 } from "@adh-sdk/auth/client";

export interface ArchivedWorkspace {
  /** The organization id — what POST /v1/organizations/{id}/restore takes */
  id: string;
  slug: string;
  name: string;
  type: "organization";
  /** When the organization was archived (DB timestamp text, not RFC3339) */
  archivedAt: string;
  /** False once org.<slug> has been claimed by someone else — a restore would 409 */
  handleAvailable: boolean;
  /** False when the caller can see the org (they are a member) but may not restore it. True for
   *  whoever administers the org: its owner, a holder of its Admin role, or an admin of an
   *  organization that owns it. */
  canRestore: boolean;
}

export type ArchivedWorkspaceList = ArchivedWorkspace[];

interface V1ArchivedWorkspace {
  id: string;
  slug: string;
  name: string;
  type: "organization";
  archived_at: string;
  handle_available: boolean;
  can_restore: boolean;
}

export const ARCHIVED_WORKSPACES_QUERY_KEY = ["archived-workspaces"] as const;

export function useArchivedWorkspaces() {
  return useQuery<ArchivedWorkspaceList>({
    queryKey: ARCHIVED_WORKSPACES_QUERY_KEY,
    queryFn: async () =>
      (await listAllV1<V1ArchivedWorkspace>("/api/v1/workspaces?archived=true")).map((w) => ({
        id: w.id,
        slug: w.slug,
        name: w.name,
        type: w.type,
        archivedAt: w.archived_at,
        handleAvailable: w.handle_available,
        canRestore: w.can_restore,
      })),
    retry: false,
  });
}
