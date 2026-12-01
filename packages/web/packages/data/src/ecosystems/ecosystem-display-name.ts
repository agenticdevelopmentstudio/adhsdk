// What an ecosystem is CALLED in the UI, as opposed to the name stored on its row.
//
// Pure — no React, no fetch — so any surface that lists ecosystems names them one way.

import type { WorkspaceType } from "../workspaces";

/**
 * The name to show for an ecosystem. Every ecosystem reads by its stored name except an
 * organization's hub-data ecosystem (`type: "organization"`), which reads by the ORGANIZATION'S
 * name: the backend stamps that row with the fixed name "Organization" (its `HUB_DATA_NAME`), and
 * inside the FishLamp Design workspace a row labelled "Organization" says less than one labelled
 * "FishLamp Design". The stored name is not migrated; this is presentation only, so a form that
 * edits the row still reads and writes `eco.name`.
 *
 * `owner` is the workspace row (`/v1/workspaces`) that OWNS the ecosystem — the caller must know
 * that it does (a workspace's owned list), because nothing on the ecosystem row names its owner's
 * display name. Only an `organization` workspace with a non-blank name renames the row: a personal
 * ecosystem keeps "Personal", a team owns no hub-data ecosystem, and a blank or still-loading
 * workspace name falls back to the stored one rather than showing nothing.
 */
export function ecosystemDisplayName(
  eco: { name: string; type?: string },
  owner?: { name: string; type: WorkspaceType } | null,
): string {
  if (eco.type !== "organization" || owner?.type !== "organization") return eco.name;
  return owner.name.trim() || eco.name;
}
