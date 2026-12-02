// What an ecosystem is CALLED in the UI, as opposed to the name stored on its row.
//
// Pure — no React, no fetch — so any surface that lists ecosystems names them one way.

import type { WorkspaceType } from "../workspaces";

/**
 * The name to show for an ecosystem. Every ecosystem reads by its stored name except the two
 * hub-data ecosystems, which read by their OWNER'S name:
 *
 * - an organization's (`type: "organization"`) reads by the organization's name. The backend
 *   stamps that row with the fixed name "Organization" (its `HUB_DATA_NAME`), and inside the
 *   FishLamp Design workspace a row labelled "Organization" says less than one labelled
 *   "FishLamp Design".
 * - an individual's (`type: "personal"`) reads by the person's display name, for the same reason:
 *   the row is stamped "Personal", and "Mike Fullerton" says whose it is (Mike, 2026-12-02).
 *
 * The stored name is not migrated; this is presentation only, so a form that edits the row still
 * reads and writes `eco.name`.
 *
 * `owner` is the workspace row (`/v1/workspaces`) that OWNS the ecosystem — the caller must know
 * that it does (a workspace's owned list), because nothing on the ecosystem row names its owner's
 * display name. A row is renamed only by an owner of its own kind (an `organization` workspace for
 * the organization row, an `individual` one for the personal row) with a non-blank name: a team
 * owns no hub-data ecosystem, and a blank or still-loading workspace name falls back to the stored
 * one rather than showing nothing.
 */
export function ecosystemDisplayName(
  eco: { name: string; type?: string },
  owner?: { name: string; type: WorkspaceType } | null,
): string {
  const renames =
    (eco.type === "organization" && owner?.type === "organization") ||
    (eco.type === "personal" && owner?.type === "individual");
  if (!renames || !owner) return eco.name;
  return owner.name.trim() || eco.name;
}
