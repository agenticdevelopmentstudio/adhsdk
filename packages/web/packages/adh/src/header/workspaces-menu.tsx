'use client'

import { createContext, useContext, type ReactNode } from 'react'

// ─────────────────────────────────────────────────────────────────────────────
// Workspaces flyout context — the data behind the site menu's signed-in
// "Workspaces" sub-item. The list is hub-specific (react-query against the hub
// API + the hub's slug/label helpers), but the menu lives in shared chrome that
// can't import the hub. So the hub PRE-RESOLVES each workspace into a plain
// {@link MenuWorkspace} and injects the list through this context; the shared menu
// stays dumb. Off the hub (no provider) the menu simply hides the Workspaces row.

/** A workspace as the menu needs it — fully pre-resolved by the hub (no slug/label
 *  logic in shared chrome). */
export type MenuWorkspace = {
  /** Stable id (the hub's workspace composite id) — React key + de-dupe. */
  id: string
  /** Display label (e.g. "My Workspace" for the individual one, else the name). */
  label: string
  /** Destination href — the workspace's home. Absent when choosing the row only records a pick
   *  ({@link WorkspacesMenu.scopesOwnershipOnly}): the row is then an action, not a link, so no
   *  click, open-in-new-tab or copied link can take the visitor to the workspace's content. */
  href?: string
  /** True for the currently-active workspace. */
  current?: boolean
  /** Which kind of workspace this is, so the menu can section the rows — the personal workspace
   *  under "Workspaces", then "Organizations", then "Teams" (Mike, 2026-12-02: "the personal
   *  workspace first, then an Organizations subtitle with the orgs under it"). Resolved by the
   *  host from its own row type (the hub's `individual` is `personal`), because shared chrome may
   *  not know what a workspace row is. Optional so a host that says nothing keeps the one
   *  undivided list it always had: a row with no kind stays under "Workspaces". */
  kind?: MenuWorkspaceKind
}

/** The sections the workspace menu draws, in its order. See {@link MenuWorkspace.kind}. */
export type MenuWorkspaceKind = 'personal' | 'organization' | 'team'

/** The Workspaces flyout's data + loading state. */
export type WorkspacesMenu = {
  workspaces: MenuWorkspace[]
  loading: boolean
  /** True when the list could not be fetched. Optional so a host with nothing to fail (a
   *  canned list) need not say so. It exists because "no rows, not loading" was all the menu
   *  could see, and it told someone whose fetch had failed that they had "No workspaces yet" —
   *  a false statement about their account, where the truth is that we could not ask. */
  error?: boolean
  /** How a chosen row switches, when the host has something better than following `href`. The
   *  hub fills it while a workspace route is mounted, and what it adds is the FEATURE: its switch
   *  keeps the page you are on under the new workspace (the route's `switchHrefFor`), where a
   *  plain `href` lands on the bare workspace. Remembering the pick is NOT the difference: the
   *  route records any fresh arrival on a `/<slug>` it did not seed itself — a followed link and
   *  the back button alike — as the preference (teams excepted; see `useWorkspaceRoute`), so a
   *  plain link is remembered too. Absent ⇒ the menu navigates to `href`. */
  select?: (workspace: MenuWorkspace) => void
  /** True when {@link select} leaves the visitor on the page they are on (a satellite's pick only
   *  RECORDS the preference). The menu then skips the leave-this-page confirmation: nothing unsaved
   *  is lost, and a refused prompt would drop the pick for no reason. Absent ⇒ a pick navigates. */
  selectStaysOnPage?: boolean
  /** Where the header swaps the site menu for the workspace menu, signed in. True: on EVERY route
   *  of this site — how a satellite, which has no workspace routes, opts in (the shared
   *  `SiteWorkspacesMenuProvider` sets it in its default `switchBy="preference"`). Absent: only on
   *  the hub's workspace routes (`isWorkspaceMenuRoute`), which is the hub's rule. */
  everyRoute?: boolean
  /** True when the menu ONLY scopes ownership: it picks whose data this site writes, and nothing in
   *  the header leaves the site for the hub's content. Set by a satellite's feed (the shared
   *  `SiteWorkspacesMenuProvider` in its default `switchBy="preference"`). The header then points
   *  the signed-in Home (the name + avatar link and the avatar menu's Home) at this site's own
   *  landing, never the hub's `/home`, which opens a workspace's whole content. Absent: the hub's
   *  rule, where Home is the family's "take me to my workspace" URL. */
  scopesOwnershipOnly?: boolean
  /** True when the menu lists the host's rows and no others: `WorkspaceMenu` then adds neither its
   *  Admin row nor its Help row. Set by the admin console, whose three rows are its three
   *  workspaces (the user's own, Admin Configuration, Hub Configuration) — an Admin row there
   *  would point at the site it is on, and its Help is not one of the three. A phone's site-nav
   *  rows and the settings gear are not what this is about, and stay. Absent: the menu is as it
   *  was, for the hub and the satellites. */
  ownRowsOnly?: boolean
}

const WorkspacesMenuContext = createContext<WorkspacesMenu | null>(null)

/** Provide the site menu's Workspaces data (hub-only). Absent off the hub, so the
 *  menu hides the Workspaces row there. */
export function WorkspacesMenuProvider({
  value,
  children,
}: {
  value: WorkspacesMenu
  children: ReactNode
}): ReactNode {
  return <WorkspacesMenuContext.Provider value={value}>{children}</WorkspacesMenuContext.Provider>
}

/** Read the Workspaces flyout data, or null when no provider is mounted (off-hub). */
export function useWorkspacesMenu(): WorkspacesMenu | null {
  return useContext(WorkspacesMenuContext)
}
