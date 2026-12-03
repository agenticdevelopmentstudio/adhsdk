'use client'

import { Fragment, type ReactElement } from 'react'
import { usePathname } from 'next/navigation'
import { type SiteMenuChromeProps } from './SiteMenu'
import { MarketingSiteMenu } from './MarketingSiteMenu'
import { WorkspaceSiteMenu } from './WorkspaceSiteMenu'
import { WorkspaceMenu } from './WorkspaceMenu'
// The package path, like SiteMenu's: the context must be the ONE the host's provider fills.
import { useWorkspacesMenu } from '@adh-sdk/adh/header'
import { isWorkspaceMenuRoute } from './activeMenuGroups'
import { PrefetchSiblingSites } from './PrefetchSiblingSites'

export type SiteMenuSwitcherProps = SiteMenuChromeProps

/**
 * The header site-name dropdown — a thin DISPATCHER with no menu content of its
 * own. It picks one of the two config-only site menus by ROUTE: on an app route on
 * the hub (`/home` or a feature route like `/ecosystems`) it renders the
 * {@link WorkspaceSiteMenu}; on the marketing landing `/`, every other hub page,
 * satellites, and signed out it renders the {@link MarketingSiteMenu}. All menu
 * logic lives in {@link SiteMenu}; the two configs are fully independent.
 *
 * REGISTRY-AWARE composition (adh's site menu taxonomy — recents, workspaces, the
 * fleet tree). Named `SiteMenuSwitcher` rather than `SiteSwitcher`: this package already
 * has a `SiteSwitcher` — the registry-FREE primitive (plain caller-supplied
 * `sites` list, no menu taxonomy) that `AdhHeader`'s `siteSwitcher` slot expects.
 * The two are unrelated components that happen to share a role name; this one is
 * adh's actual switcher, injected through that slot by {@link SiteHeader}.
 *
 * SIGNED IN, ON A WORKSPACE ROUTE, on a host that supplies the user's workspaces (the hub, via
 * WorkspacesMenuProvider), the fleet menu is set aside and the slot holds the
 * {@link WorkspaceMenu} instead — inside the product, switching workspace is the everyday move.
 * Everywhere else — the landing `/` and the other marketing routes, even signed in — keeps the
 * site menu: the swap once ignored the route and took the site menu off `/` for every signed-in
 * visitor (Mike, 2026-09-24). A host with no provider keeps the site menu at every auth state: it
 * has no workspaces to offer.
 *
 * A SATELLITE opts in by mounting the shared `SiteWorkspacesMenuProvider`
 * (`@adh-sdk/adh/header/workspaces-feed`), whose value says `everyRoute`: it has no workspace
 * routes, so signed in the workspace menu holds the slot on every route, and signed out the site
 * menu does, as before.
 *
 * The swap drops what is about SITES (the family tree, Home, Recents), the signed-out rows (which
 * cannot apply) and `triggerContent` (the WorkspaceMenu's trigger is its own). Everything else
 * passes through, `userIsAdmin` included. It used not to: the WorkspaceMenu carried no admin
 * consoles, they being other sites reached from the site menu off the workspace routes. Since
 * 2026-12-02 (Mike: "if the user is an adh admin, add Admin in its own section under the orgs, a
 * link to the admin site") it shows an admin one Admin row to the admin site, and needs the flag
 * for that. Builds and Fleet Monitor are still reached from the site menu only.
 */
export function SiteMenuSwitcher(props: SiteMenuSwitcherProps): ReactElement {
  const pathname = usePathname() ?? '/'
  const onWorkspaceRoute = isWorkspaceMenuRoute(props.currentSiteId, pathname)
  const workspacesMenu = useWorkspacesMenu()
  // A site opts in by mounting a provider; the provider says where (WorkspacesMenu.everyRoute).
  if (props.authenticated && workspacesMenu && (workspacesMenu.everyRoute || onWorkspaceRoute)) {
    return (
      <WorkspaceMenu
        menu={workspacesMenu}
        currentSiteId={props.currentSiteId}
        resolveHref={props.resolveHref}
        personalSlug={props.personalSlug}
        hubOffersFeature={props.hubOffersFeature}
        userIsAdmin={props.userIsAdmin}
        onSettings={props.onSettings}
        settingsHref={props.settingsHref}
        navLinks={props.navLinks}
        triggerClassName={props.triggerClassName}
      />
    )
  }
  return (
    <Fragment>
      {/* Prerender same-site siblings on hover so the switch is instant + flash-free
          (local dev only; a no-op cross-site). See PrefetchSiblingSites. */}
      <PrefetchSiblingSites />
      {onWorkspaceRoute ? <WorkspaceSiteMenu {...props} /> : <MarketingSiteMenu {...props} />}
    </Fragment>
  )
}
