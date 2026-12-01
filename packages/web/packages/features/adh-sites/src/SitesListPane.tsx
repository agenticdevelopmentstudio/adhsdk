"use client";

import type { AdhManagedSite, AdhOwnerSite } from "@adh-sdk/data/adh-sites";

export interface SitesListPaneProps {
  /** The active and inactive sites: the manager's list for a manager, the visitor list for a member
   *  (a member's rows are `AdhOwnerSite`, with no `schedule`). */
  sites: ReadonlyArray<AdhManagedSite | AdhOwnerSite>;
  /** The archived sites (a manager's `?state=archived` list); empty for a member. */
  archived: readonly AdhManagedSite[];
  /** Open with the Archived section unfolded (the `["archived"]` path). */
  archivedOpen: boolean;
  canManage: boolean;
}

/** The sites list and its Archived section. A placeholder: Task 3 draws the table. */
export function SitesListPane(_props: SitesListPaneProps) {
  return <h2 className="p-6 text-lg font-semibold text-apt-text">Sites</h2>;
}
