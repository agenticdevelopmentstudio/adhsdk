'use client'

import { useCallback, useMemo, type ReactElement } from 'react'
import { usePathname, useRouter } from 'next/navigation'
import { ChevronDown } from 'lucide-react'
import { confirmNavigation } from '@adh-sdk/ui/lib/navigation-guard'
import {
  HubMark,
  NavigationPopover,
  type PopoverEntry,
  type PopoverItem,
  type PopoverListEntry,
} from '@adh-sdk/adh/header'
// Type-only, so erased: a VALUE import of the sibling would bundle a second copy of its context.
import type { MenuWorkspace, MenuWorkspaceKind, WorkspacesMenu } from './workspaces-menu'
import { useHubPreferences } from '@adh-sdk/adh/header/hub-preferences'
import { useHeaderLinksCollapsed } from './useHeaderLinksCollapsed'
import { buildSiteNavEntries } from './siteNavEntries'
import { menuIcon } from './menu-icons'
import { useSiteMenu } from './useSiteMenu'
import { helpEntry, settingsTrailing } from './menuChrome'
import type { MenuGroup, SiteMenuChromeProps } from './SiteMenu'
import type { SiteId } from '@adh-sdk/adh-registry'

// The personal workspace's section (and every row whose host named no kind). Distinct from
// SITE_NAV_SECTION (3), which sits above them on a phone, so the divider — and the "Workspaces"
// heading — fall between the two.
const WORKSPACES_SECTION = 0
// Help closes the list under a divider of its own, apart from the workspaces.
const HELP_SECTION = 1
// The organizations, then the teams, then an admin's one Admin row, each a section of its own so
// a divider and a heading fall above it (Mike, 2026-12-02: "the personal workspace first, then an
// Organizations subtitle with the orgs under it", and Admin "in its own section under the orgs").
// The numbers are only identities — the ORDER is the order the rows are listed in `entries` —
// and they skip 3 because that is SITE_NAV_SECTION's, which a phone lists in this same menu.
const ORGANIZATIONS_SECTION = 4
const TEAMS_SECTION = 5
const ADMIN_SECTION = 6
// Named, because on a phone the site's own nav rows sit above the workspaces in this same
// list, and without a heading nothing says where one population ends and the other begins. The
// organizations and teams are named for the same reason the request gave: a list of names says
// nothing about which of them is yours and which you are a member of.
const SECTION_LABELS = {
  [WORKSPACES_SECTION]: 'Workspaces',
  [ORGANIZATIONS_SECTION]: 'Organizations',
  [TEAMS_SECTION]: 'Teams',
  [ADMIN_SECTION]: 'Admin',
}
// Which section a row goes in. A row with no kind stays with the personal workspace, so a host
// that says nothing about kinds keeps the one undivided "Workspaces" list it always had. So does a
// row whose kind this menu does not know: the type rules one out, but a host that builds its rows
// from a wire value (or plain JS) can still hand one over, and a row that maps to no section is in
// none of SECTION_ORDER's lists — it would vanish from the menu rather than land somewhere.
const SECTION_FOR_KIND: Record<MenuWorkspaceKind, number> = {
  personal: WORKSPACES_SECTION,
  organization: ORGANIZATIONS_SECTION,
  team: TEAMS_SECTION,
}
const SECTION_ORDER = [WORKSPACES_SECTION, ORGANIZATIONS_SECTION, TEAMS_SECTION]
function sectionOf(w: MenuWorkspace): number {
  return (w.kind && SECTION_FOR_KIND[w.kind]) ?? WORKSPACES_SECTION
}

// No site rows for anyone but an admin, and for an admin one. The platform's Toolkit, Tools and
// Support, and an admin's operations consoles, used to close this list; Mike took them out on
// 2026-09-26 — this menu is the WORKSPACES. That is not a like-for-like swap. Builds and Fleet
// Monitor were consoles of their own, and they lost their door on a workspace route: an admin
// reaches them from the site menu on the landing and the marketing routes (ADMIN_MENU_GROUPS),
// and from nowhere inside a workspace. The same holds for Toolkit, Tools and Support.
//
// The operations console itself got its door back on 2026-12-02 (Mike: "if the user is an adh
// admin, add Admin in its own section under the orgs, a link to the admin site"): ADMIN_GROUPS,
// one row, the admin site alone — the hub's Admin workspace is gone and its path redirects there,
// so the admin site IS the console. Not the site menu's whole Admin flyout: Builds and Fleet
// Monitor stay where they were.
//
// The row is a registry `site` row, not a hard-coded URL, so useSiteMenu resolves it exactly as
// the site menu resolves its own Admin rows: the admin site's host for the environment you are in
// (testing, staging, production, local), the theme carry and the SSO wrap (`resolveHref`), and on
// choosing it a cross-site full-page load. `external` because the console has no workspace of
// yours to carry and no in-hub route: the row means "open the admin site", its landing.
//
// Both lists are module-level so each keeps one identity across renders — useSiteMenu memoizes its
// rows on it. useSiteMenu is called with the empty one for its `navigate`, which the phone's nav
// rows go through.
const NO_SITE_GROUPS: MenuGroup[] = []
/** The admin site's registry id; a workspaceMenu test holds it to ADMIN_SITE_IDS, so a rename in
 *  the registry fails there rather than leaving the row silently resolving to nothing. */
export const ADMIN_CONSOLE_SITE_ID = 'admin' satisfies SiteId
const ADMIN_GROUPS: MenuGroup[] = [
  {
    kind: 'leaf',
    section: ADMIN_SECTION,
    link: { site: ADMIN_CONSOLE_SITE_ID, label: 'Admin', external: true },
  },
]

export type WorkspaceMenuProps = Pick<
  SiteMenuChromeProps,
  | 'currentSiteId'
  | 'resolveHref'
  | 'personalSlug'
  | 'hubOffersFeature'
  | 'userIsAdmin'
  | 'onSettings'
  | 'settingsHref'
  | 'navLinks'
  | 'triggerClassName'
> & {
  /** The signed-in user's workspaces, pre-resolved by the host (see WorkspacesMenuProvider). */
  menu: WorkspacesMenu
}

/**
 * The signed-in header's switcher: the user's WORKSPACES, in the site menu's own engine
 * ({@link NavigationPopover} — search, keyboard browse, the global chord) and in the site menu's
 * spot, behind the same hub mark.
 *
 * It replaced two things at once. The fleet site menu is set aside for a signed-in user — a
 * person inside a workspace switches workspaces far more than they switch sites — and the
 * "Workspace [name ▾]" bar under the header is gone, because the control it held is now here. The
 * trigger reads as the workspace you are in, which is what the bar's label + picker said with two
 * elements and a second row of chrome.
 *
 * Data-free, like the site menu: the host resolves every row (label, destination, which one is
 * current), so no workspace or slug logic lives in shared chrome. Choosing a row is an ordinary
 * SPA navigation — or, where the host supplies `menu.select`, the host's own switch, which is how
 * the hub keeps the current feature under the new workspace (see WorkspacesMenu.select).
 *
 * The rows are sectioned by the kind the host gives each one ({@link MenuWorkspace.kind}): the
 * personal workspace under "Workspaces", then "Organizations", then "Teams" (only the hub lists
 * teams), each heading drawn only over rows of its own. Then, for an adh admin, an "Admin" section
 * with one row to the admin site; then Help. A host that sets `menu.ownRowsOnly` (the admin
 * console, whose rows are its three workspaces) gets neither of those two: its rows are the list.
 *
 * What it keeps of the site menu it replaced is what is not about SITES: Help, the settings gear
 * (both {@link helpEntry} / {@link settingsTrailing}, shared with SiteMenu), and the site's own
 * nav on a phone. It carries no site rows but the admin's one (see NO_SITE_GROUPS).
 *
 * ⚠️ As in the site menu, showing the Admin row is not authorization: the admin site does its own.
 * `userIsAdmin` must be exactly true; undefined (the flag resolves with the session) is false.
 */
export function WorkspaceMenu({
  menu,
  currentSiteId,
  resolveHref,
  personalSlug,
  hubOffersFeature,
  userIsAdmin,
  onSettings,
  settingsHref,
  navLinks,
  triggerClassName,
}: WorkspaceMenuProps): ReactElement {
  const router = useRouter()
  const pathname = usePathname() ?? '/'
  const { siteMenuShortcut } = useHubPreferences()
  const current = menu.workspaces.find((w) => w.current)
  const label = current?.label ?? (menu.loading ? 'Loading…' : 'Workspaces')
  // "Workspace" follows a real name only: "Loading… Workspace" and "Workspaces Workspace" are
  // not phrases, and a placeholder is not a workspace you are in. Nor does it follow a label that
  // already ends in the word: the hub labels a nameless workspace "My Workspace" or "Workspace"
  // (its workspaceListLabel), and the trigger read "My Workspace Workspace".
  const suffixed = current != null && !/\bworkspace$/i.test(label.trim())
  const triggerText = suffixed ? `${label} Workspace` : label

  // The rows — or, with none to show, ONE line of text saying why, where the rows would be. Not
  // a row (see PopoverNotice): the "Loading…" / "No workspaces yet" rows this used to push were
  // menuitems the arrow keys landed on and Enter "chose", closing the menu and going nowhere.
  // The three texts are three different facts, so they are told apart: we are still asking; we
  // could not ask — a failed fetch is not an empty account, and telling its owner "No workspaces
  // yet" is false; or the account really has none.
  const workspaceRows = useMemo<PopoverListEntry[]>(() => {
    if (!menu.workspaces.length) {
      return [
        {
          kind: 'notice',
          section: WORKSPACES_SECTION,
          // One key for all three, so a change of text (loading → failed) updates the one live
          // region, which announces it, instead of mounting a new one, which may not be.
          key: 'ws:status',
          text: menu.loading
            ? 'Loading…'
            : menu.error
              ? "Couldn't load your workspaces"
              : 'No workspaces yet',
        },
      ]
    }
    // Grouped by section in SECTION_ORDER, each section keeping the host's order within it — the
    // engine draws a heading and divider wherever the section changes, so a section's rows must
    // sit together or its heading would be drawn twice.
    const ordered = SECTION_ORDER.flatMap((section) =>
      menu.workspaces.filter((w) => sectionOf(w) === section),
    )
    return ordered.map((w) => ({
      kind: 'leaf',
      section: sectionOf(w),
      item: {
        key: `ws:${w.id}`,
        label: w.label,
        href: w.href,
        icon: menuIcon('workspaces'),
        current: w.current,
      },
    }))
  }, [menu])

  // For its `navigate`, which the phone's nav rows and the Admin row go through, and for the
  // Admin row itself, the one site row there is (see NO_SITE_GROUPS / ADMIN_GROUPS) — exactly
  // true only, as the site menu asks it, and never for a host whose own rows are the whole menu
  // (WorkspacesMenu.ownRowsOnly). `authenticated: true` because this menu is only ever
  // mounted signed in (SiteMenuSwitcher), so there is no auth state to pass along.
  const {
    entries: adminRows,
    navigate: navigateSiteRow,
    helpHref,
  } = useSiteMenu(userIsAdmin === true && !menu.ownRowsOnly ? ADMIN_GROUPS : NO_SITE_GROUPS, {
    currentSiteId,
    resolveHref,
    personalSlug,
    authenticated: true,
    hubOffersFeature,
  })

  // The site's own primary nav, exactly while the bar has dropped it (below 768px) — the same
  // hand-over the site menu does, because on a phone whichever menu sits in this slot IS the
  // site's navigation. See SiteMenu's `navSection`.
  const linksCollapsed = useHeaderLinksCollapsed()
  const navSection = useMemo<PopoverEntry[]>(
    () => (linksCollapsed ? buildSiteNavEntries(navLinks, { pathname }) : []),
    [linksCollapsed, navLinks, pathname],
  )

  const entries = useMemo<PopoverListEntry[]>(
    () => [
      ...navSection,
      ...workspaceRows,
      ...adminRows,
      // A host whose rows are the whole menu (WorkspacesMenu.ownRowsOnly) gets no Help row either.
      ...(menu.ownRowsOnly
        ? []
        : [helpEntry(helpHref, HELP_SECTION, currentSiteId === 'hub-help')]),
    ],
    [navSection, workspaceRows, adminRows, helpHref, currentSiteId, menu.ownRowsOnly],
  )

  const navigate = useCallback(
    (item: PopoverItem): void => {
      const workspace = menu.workspaces.find((w) => `ws:${w.id}` === item.key)
      // Every other row — the site's own nav on a phone, and an admin's Admin row — is a
      // site-menu destination, and goes the site menu's way: same-origin through the router,
      // cross-site (the admin site) as a full-page load, after the leave-this-page confirmation.
      if (!workspace) {
        navigateSiteRow(item)
        return
      }
      // A pick that stays on the page leaves nothing unsaved behind, so it asks nothing.
      if (menu.select && menu.selectStaysOnPage) {
        menu.select(workspace)
        return
      }
      void confirmNavigation().then((ok) => {
        if (!ok) return
        if (menu.select) menu.select(workspace)
        else if (workspace.href) router.push(workspace.href)
      })
    },
    [menu, router, navigateSiteRow],
  )

  return (
    <NavigationPopover
      entries={entries}
      openShortcut={{ keys: siteMenuShortcut, label: 'Workspace menu' }}
      onChoose={navigate}
      // The NAME starts with exactly the text on screen — "<name> Workspace" — because a speech
      // user says what they see ("click Acme Workspace"), and a name that did not contain it
      // fails WCAG 2.5.3 (label in name). The part after the dash says what the button does,
      // which the visible text leaves to the chevron.
      triggerLabel={`${triggerText} — switch workspace`}
      // One line: the mark, the name, then the word "Workspace", so the name says WHAT it is. It
      // replaced a small "Workspace:" caption stacked above the name (Mike, 2026-09-24). The word
      // is on the TRIGGER only — a menu row is already under a "Workspaces" heading. It is its
      // own span so that a long name clips before it, and the word never does.
      triggerContent={
        <>
          <HubMark className="adh-nav-popover__mark" />
          <span className="adh-workspace-trigger__name">
            <span className="adh-workspace-trigger__label">{label}</span>
            {suffixed ? <span className="adh-workspace-trigger__suffix">Workspace</span> : null}
            <ChevronDown className="adh-nav-popover__chevron" aria-hidden />
          </span>
        </>
      }
      triggerClassName={triggerClassName}
      placeholder="Search workspaces"
      emptyLabel="No matching workspaces"
      sectionLabels={SECTION_LABELS}
      // The site menu's own gear (signed in by construction — see settingsTrailing).
      commandTrailing={({ close }) => settingsTrailing({ close, onSettings, settingsHref })}
    />
  )
}
