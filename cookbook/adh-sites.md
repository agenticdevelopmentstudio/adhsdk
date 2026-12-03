---
id: c476a083-02a4-44ae-ba3e-2544f7dfb3ee
title: "ADH Sites Feature"
type: ingredient
version: 2.0.0
status: review
language: en
created: 2026-12-01
modified: 2026-12-02
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The hub's Sites feature: rail level, path grammar, sites list, new site wizard, site view with its controls, layout view, and site settings with its Files card."
platforms:
  - typescript
  - web
tags:
  - site
  - hub
  - feature
depends-on:
  - 8d7e497a-7d39-4cff-a094-11d3950ed43a
  - 0f0539e6-bc57-4eab-a3ff-ce3e8b35bdaf
related: []
references: []
approved-by: ""
approved-date: ""
---

# ADH Sites Feature

## Overview

`@adh-sdk/adh-sites` is the hub's Sites feature: the pages where a workspace sees and manages its ADH sites, the small live pages its people and models publish and feed with data. A host mounts one component, `AdhSitesFeature`, under `/<workspace>/sites`, and gives it the workspace slug, the path segments below that prefix and a `navigate` callback. The feature does the rest. A visitor (someone signed out, or signed in but not a member of the workspace) gets a second component, `AdhSitesVisitorFeature`, mounted by the host at the same paths.

A site's public address is `/<ecosystem handle>/sites/<site slug>`. The handle names the site's ecosystem, not the workspace; the two are the same word only for a workspace's own ecosystem. The backend answers every site with `address: { ecosystem, site, path }`, and the feature builds an address from that, or from the scope's `siteHandle`, never from the workspace slug. A site slug is unique within its ecosystem. No pane changes a handle.

- **The scope.** `useSitesScope` resolves the workspace's infrastructure ecosystem through `useWorkspaceDefaultEcosystemId`. The sites live in that ecosystem. A caller who manages it (`canManage`) reads the manager routes and sees every control; a plain member reads the visitor list for the workspace's handle and sees no controls. The scope also carries `siteHandle`, the ecosystem's handle in its sites' addresses.
- **The visitor view.** `AdhSitesVisitorFeature` takes the owner's handle, the path, `navigate`, the host's sign-in link and, optionally, `onMoved`, which it calls with a site's current path when the site asked for is served at another address now. It draws the owner's header (avatar and name from `usePublicPrincipal`) over a card per active site the visitor may see, or one site under a slim owner and title bar through `LiveSite`'s visitor routes. Every other path, and a site the visitor may not see, draws "This site is not available", with a Sign in link for a signed-out visitor. It has no rail level, no management control and no workspace or tenant context.
- **The rail level.** The feature publishes one "Sites" level into the hub's rail stack (`StackLevels`), with a row per live site, an "Archived (N)" row for a manager, and a "New site" tool that opens the wizard for a manager. With no rail host above it, `RailHostBoundary` draws the stack itself.
- **The path grammar.** `parseSitesPath` and `sitesPathOf` turn the segments below `/<workspace>/sites` into one of five views, and back: the list (optionally with Archived unfolded), the new site wizard (optionally with a template chosen), a site, a site's settings, or a site's layout. They are plain functions so a host's server page can read the same grammar.
- **The list.** `SitesListPane` draws the heading and counts, a table of the active and inactive sites with their row actions, an empty state with template starters when there are none, and, for a manager, the `ArchivedSitesCard` under it.
- **The new site wizard.** `NewSiteWizard` is a dialog over the list that walks a manager through a starting point (`SiteTemplateGallery`), a name and slug, an arrangement of the page (`SiteArranger`, for Custom only), access and lifespan (`SiteAccessFields`), and a Done step with the commands that push data to the new site.
- **The site view.** `SiteViewPane` draws one site through `LiveSite` from `@adh-sdk/site-renderer/live`. For a manager it hoists the title and `SiteHeaderControls` (state, visibility, lifespan with Extend, Edit layout, settings gear) into the detail header and shows `SiteStateBanner` over an inactive or archived site.
- **The layout view.** `SiteLayoutPane` lets a manager change an existing site's page with the same `SiteArranger`, check it with the backend's validator, and save only the document.
- **The settings.** `SiteSettingsPane` is a manager-only form (General, Access, Lifespan) with the `SiteDataSection` card, the `SiteFilesSection` card and a Danger zone beside it. Save sends one PATCH carrying only the changed fields, built by the plain functions in `site-settings-form.ts`. The Access and Lifespan controls are `SiteAccessFields`, shared with the wizard.

The arranger rests on plain modules with no React: `site-document-edit.ts` (pure edits of a page document, held to the catalog's rules), `site-prop-kind.ts` (which field draws a catalog prop), `site-slug.ts` (the slug grammar and the slug a title gives), `site-push-commands.ts` (the Done step's `adh` commands) and `site-file-accept.ts` (which files the Files card takes).

All reads and writes go through `@adh-sdk/data/adh-sites` (`useManagedSites`, `useManagedSite`, `useOwnerSites`, `useSitesSettings`, `useSiteEcosystemAddress`, `useManagedSiteFiles`, `useAdhSiteMutations`, `validateManagedSiteDocument`, `siteRefusalCode`, `fetchSiteData`, `fetchSiteLogStreams`, `isSitesFeatureOff`); the feature makes no request of its own. The element catalog, its rules and the templates come from `@adh-sdk/site-renderer`. Relative times come from `site-time.ts`, read against one clock (`useSitesNow`) that the scope provider, and the visitor list, tick every 30 seconds. The package's public exports are `AdhSitesFeature`, `AdhSitesVisitorFeature`, `NewSiteWizard`, `SiteArranger`, `SiteLayoutPane` and `SiteFilesSection` with their props types, the path grammar (`parseSitesPath`, `sitesPathOf`, `SitesView`), the slug rules (`siteSlugFromTitle`, `siteSlugProblem`, `SITE_SLUG_PATTERN`, `SITE_SLUG_MAX`, `RESERVED_SITE_SLUG_SET`), the document edits (`emptySiteDocument`, `cloneSiteDocument`, `newSiteElementId`, `canAddSiteElement`, `addSiteElement`, `moveSiteElement`, `shiftSiteElement`, `removeSiteElement`, `setSiteElementProp`, `siteElementRows`, `siteElementDataKey`, `siteElementAtPointer`, `SiteElementRow`), `sitePushCommands`, and the time wording (`agoText`, `untilText`, `lifespanText`, `spanLabel` and their types).

## Behavioral Requirements

### The feature and its props

- **feature-props**: `AdhSitesFeature` MUST take `workspaceSlug` (the workspace whose sites to show, also the visitor routes' owner handle), `path` (the segments below `/<workspace>/sites`) and `navigate(segments)` (go to new segments below that prefix), and MAY take `ecosystemId` (the ecosystem to show instead of the workspace's; see named-ecosystem-scope) and `onMoved(path)` (see **member-moved**).
- **rail-host-boundary**: `AdhSitesFeature` MUST render its body inside `RailHostBoundary`, so the level merges into a host's rail stack when there is one and the feature draws its own stack when there is not.
- **resolve-scope**: The feature MUST resolve its scope with `useSitesScope(workspaceSlug, ecosystemId)`. With no `ecosystemId` it resolves the workspace's infrastructure ecosystem: status `loading` while the ecosystem lookup is pending, `error` when it failed to load, `ready` when it gave an ecosystem id, and `none` otherwise; `canManage` MUST be true only when the status is `ready` and the lookup says the caller manages the ecosystem; `owner` MUST be the workspace slug. `owner` is the handle a member's list is read by and MUST NOT be used as a site's address (see **site-handle**).
- **named-ecosystem-scope**: When the host passes `ecosystemId` (a product's Sites row opens the feature on that ecosystem), the scope MUST be `ready` at once with that ecosystem id, `canManage` true and `owner` the workspace slug, and the manager routes MUST read that ecosystem rather than the workspace's. The host MUST render it only for a caller who manages that ecosystem.
- **manager-reads**: For a manager the feature MUST read the ecosystem's live sites with `useManagedSites(ecosystemId)` and its archived sites with `useManagedSites(ecosystemId, "archived")`, and MUST NOT read the visitor list.
- **member-reads**: For a member (scope ready, not a manager) the feature MUST read the visitor list with `useOwnerSites(owner)` and MUST NOT read the manager routes; the member's archived list MUST be empty.
- **filter-archived-from-live**: The live list MUST exclude every site whose state is `archived`, whichever list it came from.
- **detail-loading**: While the scope is loading, the detail panel MUST show the empty state "Loading…".
- **detail-scope-error**: When the scope failed to load, the detail panel MUST show "Couldn't load this workspace's sites." with "Reload the page to try again.".
- **detail-no-ecosystem**: When the scope is `none` or has no ecosystem id, the detail panel MUST show "This workspace has no ecosystem yet." with "Sites live in the workspace's ecosystem, so there is nowhere to keep one.".
- **detail-feature-off**: When the list's error satisfies `isSitesFeatureOff` (404 `feature_not_enabled` or 403 `feature_removed`), the detail panel MUST show "Sites isn't turned on for this workspace yet." (with a named `ecosystemId`, "Sites isn't turned on for this ecosystem yet.") and the rail level MUST list no rows.
- **detail-route-view**: Once the scope is ready and the feature is on, the detail panel MUST draw the pane the path names inside `SitesScopeProvider`: `SiteViewPane` for a site view, `SiteSettingsPane` for a settings view and `SiteLayoutPane` for a layout view, each keyed by the slug; and for the list and new views "Loading…" while the list is pending, "Couldn't load the sites." with the error's message when it failed, and `SitesListPane` otherwise.
- **new-view**: For the new view the detail panel MUST draw the list as above and, only for a manager, `NewSiteWizard` over it, keyed by the template key (or the empty string), given the template key as `initialTemplateKey`, the taken slugs, and an `onClose` that navigates to the list. A member at the new view MUST see the list only.
- **taken-slugs**: The slugs handed to the wizard MUST be those of every live and every archived site the feature has read.
- **site-handle**: The first segment of a site's address, `/<siteHandle>/sites/<slug>`, MUST be the ecosystem's handle, never the workspace slug (the two are the same word only for a workspace's own ecosystem). `AdhSitesFeature` MUST read it for a manager with `useSiteEcosystemAddress(ecosystemId)`; the scope's `siteHandle` is that read's `handle`, and until it lands (and for a member, who makes no such read) it MUST be the workspace slug for the workspace's own ecosystem, and `undefined` for an ecosystem the host named with `ecosystemId`, so a pane shows no address, or `…` in place of the handle, rather than the workspace's. When that read fails and there is no handle to show, the detail panel MUST say so above the pane in an `ErrorText`: "Couldn't read this ecosystem's site address: <the error>".
- **scope-context**: `SitesScopeProvider` MUST hand every pane the ecosystem id, `canManage`, the owner handle, `siteHandle` (see **site-handle**), the workspace slug, a `navigate(view)` that calls the host's `navigate` with `sitesPathOf(view)`, and `now`.
- **one-clock**: `useSitesNow()` MUST return one `now` (epoch ms), set when it mounts and reset to the current time every 30 seconds (`CLOCK_MS`), and clear its interval when it unmounts. `SitesScopeProvider` MUST hold its `now` from `useSitesNow`, and every relative time in the feature MUST be computed from that `now`; the visitor list holds its own from the same hook.
- **context-outside-feature**: `useSitesContext` MUST throw "useSitesContext: a Sites pane rendered outside AdhSitesFeature" when no provider is above it.

### The visitor view

- **visitor-props**: `AdhSitesVisitorFeature` MUST take `owner` (the handle whose sites to show, the `<owner>` in `/<owner>/sites`), `path` (the segments below `/<owner>/sites`), `navigate(segments)` `signInHref` (the host's sign-in link, returning to this page) and, optionally, `onMoved(path)` (see **visitor-moved**). The owner is an ecosystem's site handle or a workspace's handle (its own ecosystem, and every site's address before migration 0341). It MUST need no workspace, tenant or rail provider above it, and MUST publish no rail level and draw no management control.
- **visitor-routes**: It MUST read the path with `parseSitesPath`: the list (Archived not unfolded) MUST draw the visitor list; a site view MUST draw the visitor site, keyed by the slug; every other view (`archived`, `new`, `new/<template>`, a site's `settings` or `layout`) MUST draw only the not-available state, inside `p-6`, with no site bar and no live page.
- **visitor-owner-name**: The owner MUST be named by `usePublicPrincipal(owner)`'s principal's `displayName`, or `@<owner>` when there is none (loading, missing, error or an empty name). `usePublicPrincipal` MUST answer loading on the render its slug changes, so a page never names one owner under another's handle.
- **visitor-owner-avatar**: The owner's avatar MUST show the principal's `avatarUrl` (with an empty `alt`) when it has one, over a fallback of the owner name's first letter, upper-cased, with any leading `@` dropped.
- **visitor-list**: The visitor list MUST read `useOwnerSites(owner)` and list only the sites whose state is `active`, each as a card in a list named "Sites": a button with the site's `siteDisplayName` that stretches over the card and navigates to `[slug]`, the description when there is one, the visibility chip, and `Updated <agoText>` from `updatedAt` against `useSitesNow()` when there is an `updatedAt`. Above them it MUST draw the header: the avatar (size 14), the owner name as a level-2 heading, and `@<owner> · Sites`.
- **visitor-list-states**: While the list is pending the body MUST read "Loading…"; when it failed, "Couldn't load the sites." with the error's message; with no active site, "Nothing to see here" with `<owner name> has no public sites right now.`. The header MUST stay drawn in each.
- **visitor-site-bar**: The visitor site MUST draw a navigation landmark named "Site" holding the owner's avatar (size 5), a button with the owner name that navigates to `[]`, a `/` hidden from assistive technology, and the site's name in bold: `siteDisplayName` of the owner list's row for the slug, or the slug when the list does not have it.
- **visitor-moved**: On a site view, whether the site has moved MUST be decided from the site the backend answers for the address, `useSiteFeed({ kind: "visitor", owner, slug }).site` (the same shared feed `LiveSite` reads), never from the visitor's list, which holds only the rows this reader may see: `movedTo` is `pathElsewhere(site, owner)` (`@adh-sdk/data/adh-sites`), its `address.path` when its `address.ecosystem` is not `owner` (compared lower-case), else null. When `movedTo` is not null (the site asked for is served at another address now: an old workspace address, or a handle the ecosystem gave up), the visitor feature MUST call `onMoved(movedTo)` once per address, however often the host redraws with a new `onMoved`, and the host replaces the URL with that path. It MUST NOT call `onMoved` on a site view for a site at its own address, for a site with no `address`, or when the backend answers no site (a twin of another ecosystem in the list is a different site when the owner's own site of that slug is hidden from the reader), and it MUST draw as usual when `onMoved` is not given. The bar names the feed's site, and until it answers the list's row `ownerSiteAt(list, owner, slug)` when that row is served under `owner`, else the slug. On the list view, cards MUST be keyed by the site's id. With `onMoved` given, every active row is listed, and opening a card whose `address.ecosystem` is not `owner` MUST call `onMoved(address.path)` while every other card calls `navigate([slug])`. With no `onMoved`, the list MUST show one card per slug, `ownerSitesBySlug(list, owner)` (then the active ones), and each opens with `navigate([slug])`, so no card opens a different site than its own. A public site is redirected by the host's server before the page draws; this covers a site only a signed-in reader may see.
- **visitor-live**: Under the bar it MUST draw `LiveSite` with the target `{ kind: "visitor", owner, slug }` and, as its `gone` slot, the not-available state.
- **visitor-not-available**: The not-available state MUST be an empty state with a lock icon (hidden from assistive technology), the title "This site is not available" and the description "It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with.", the same for a site the visitor may not see, an inactive, archived or missing site, and every manager path, so the page never says which.
- **visitor-sign-in**: The not-available state MUST offer a "Sign in" link to `signInHref`, drawn as a small outline button, only when `useSiteReaderSignedIn()` (`@adh-sdk/data/adh-sites`) is false; a signed-in visitor MUST see no Sign in once hydrated. The hook answers false on the server and while hydrating, so the server's HTML (which always carries the link) hydrates without a mismatch.

### The rail level

- **level-identity**: The level MUST have id `adh-sites`, title "Sites", item noun "site" and no overview row.
- **level-rows**: Each live site MUST be a row whose id is the slug, whose label is `siteDisplayName(site)` (the title, or the slug when the title is empty), whose sublabel is `<template name> · <state>`, and whose icon is a state dot: green for `active`, orange for `inactive`, dim otherwise.
- **template-name**: A template name MUST be the catalog name of the site's `templateKey` from `siteTemplates`, or "Custom" when the key is null or not in the catalog, read through the one shared `siteTemplateName` (`site-badges.tsx`) by the rail, the tables and the starters alike.
- **archived-row**: For a manager the level MUST end with a row of id `@archived`, labelled `Archived (<count>)` with an archive icon, drawn even when the count is zero, and the last site row MUST carry a divider after it; with no live sites the Archived row is the only row and no divider is drawn. A member's level MUST have no Archived row.
- **level-rows-gated**: The level MUST list no rows until the scope is ready, and none when the feature is off.
- **level-selection**: The selected row MUST be the slug for a site, settings or layout view, `@archived` for the list view with Archived open when the caller is a manager, and none otherwise (the new view included).
- **level-select**: Choosing the `@archived` row MUST navigate to `["archived"]`; choosing a site row MUST navigate to `[<slug>]`; clearing the selection MUST navigate to `[]`.
- **level-empty-label**: The level's empty label MUST be "Loading…" while the list is pending and the scope is ready, and "No sites yet" otherwise.
- **level-busy**: The level MUST show busy while the scope is loading or either list query is fetching.
- **new-site-tool**: The level's title action MUST be a ghost icon "New site" button. For a manager it MUST be enabled, titled and named "New site", and navigate to the new view. For a member it MUST be disabled with the accessible name "New site (Only people who manage this workspace's sites can create one)", wrapped in an element titled "Only people who manage this workspace's sites can create one" so the tooltip shows on the disabled button. Until the scope resolves it MUST be disabled, named "New site", with no title.

### The path grammar

- **parse-list**: `parseSitesPath` MUST return `{ kind: "list" }` when no non-empty segment remains.
- **parse-archived**: `parseSitesPath` MUST return `{ kind: "list", archived: true }` when the first segment is `archived`, whatever follows it; no site is addressable by the slug `archived`.
- **parse-new**: `parseSitesPath` MUST return `{ kind: "new" }` when the first segment is `new` and nothing follows, and `{ kind: "new", templateKey }` when a second segment follows; no site is addressable by the slug `new`.
- **parse-settings**: `parseSitesPath` MUST return `{ kind: "settings", slug }` when the second segment is `settings`.
- **parse-layout**: `parseSitesPath` MUST return `{ kind: "layout", slug }` when the second segment is `layout`.
- **parse-site**: `parseSitesPath` MUST return `{ kind: "site", slug }` for any other first segment, ignoring a second segment other than `settings` or `layout`.
- **parse-drop-empty**: `parseSitesPath` MUST drop empty segments before reading, and MUST ignore everything past the second segment.
- **reserved-slugs**: `sites-path.ts` MUST export `RESERVED_SITE_SLUGS` (`archived` and `new`, the first segments the grammar keeps for itself) and `isReservedSiteSlug(slug)`, true only for those. `settings` and `layout` are only ever second segments, so the grammar does not reserve them. The backend reserves both of them, among others (`422 slug_reserved`, adhbackend `RESERVED_SITE_SLUGS` in `lib/sites/model.ts`).
- **path-of**: `sitesPathOf` MUST return `[]` for the list (and for the list with `archived: false`), `["archived"]` for the list with `archived: true`, `["new"]` for the new view with no template key or an empty one, `["new", templateKey]` for one with a key, `[slug]` for a site, `[slug, "settings"]` for settings and `[slug, "layout"]` for the layout, so `parseSitesPath(sitesPathOf(view))` equals `view`.

### Time wording

- **duration-unit**: A duration MUST read in its largest whole unit, rounded down: `<n> s` under a minute, `<n> min` under an hour, `<n> h` under a day, and `<n> day` or `<n> days` from a day up. A negative duration MUST read as zero.
- **until-floor**: `untilText(iso, now)` MUST never read below `1 min`: a time within the coming minute, or already past, reads `1 min`.
- **ago-text**: `agoText(iso, now)` MUST read `<duration> ago`, a time slightly in the future MUST read `0 s ago`, and `null` MUST read `—`.
- **next-sweep-step**: `nextSweepStep(site)` MUST read the site's `schedule` in the order `deletesAt`, `archivesAt`, `inactivatesAt` and return the first set as `{ act: "delete" | "archive" | "inactivate", at }`, or `null` when none is set. Every place that words the next sweep action (the lifespan line and the Lifespan card) MUST branch on it.
- **lifespan-text**: `lifespanText(site, now)` MUST word `nextSweepStep(site)`, giving `deletes in <until>` (tone `danger`), `archived in <until>` (tone `warn`) or `inactive in <until>` (tone `muted`), and `no timer` (tone `dim`) when it is `null`.
- **span-label**: `spanLabel(minutes)` MUST name a span in days when it is more than one day and a whole number of days, in hours when it is a whole number of hours (so one day is `24 hours`), and in minutes otherwise, pluralising the unit unless the count is one; with `singular: true` it MUST never pluralise.
- **tone-colours**: Wherever a lifespan is drawn, the colour MUST come from the shared `LIFESPAN_TONE_CLASS` in `site-time.ts`: tone `muted` MUST use `text-apt-text-muted`, `warn` `text-apt-orange`, `danger` `text-apt-red` and `dim` `text-apt-text-dim`.

### The list

- **list-heading**: With at least one live site, `SitesListPane` MUST show the heading "Sites", the line "Small live pages that you or your models publish and feed with data." followed by `<n> site(s) · <a> active · <i> inactive`, and a "New site" button.
- **list-columns**: The table (accessible name "Sites") MUST show Site (title or slug, with `/<slug>` beneath in mono), Template, State (state badge) and Visibility (visibility chip); for a manager it MUST add Lifespan (clock icon and `lifespanText` in its tone) and Last activity (`agoText` of `lastActivityAt`). A member's table MUST have neither of those columns, because visitor rows carry no `schedule` or activity time.
- **row-actions-member**: A member's row MUST offer only Open.
- **row-actions-manager**: A manager's row MUST offer Open, then Activate (green) for an inactive site or Deactivate otherwise, then Archive and Settings.
- **row-action-labels**: Each row action MUST be a ghost icon button whose title is the act and whose accessible name is `<act> <site name>`, the name being `siteDisplayName(site)`.
- **row-action-effects**: Open MUST navigate to the site, Settings to its settings, Activate to `setState(active)`, Deactivate to `setState(inactive)` and Archive to `setState(archived)`; the list MUST NOT ask before archiving.
- **row-busy**: While a `setState` call is pending, that site's Activate, Deactivate and Archive MUST be disabled; other rows MUST stay enabled.
- **list-error**: A failed `setState` (from a row action or the Archived card's Activate) MUST show its message in the pane's one write-error line: above the table when there are live sites, and under the empty state, above the Archived card, when there are none.
- **list-empty**: With no live sites, the pane MUST show the empty state "No sites yet" with an explanation naming the address `agenticdeveloperhub.com/<siteHandle>/sites/<name>` (`…` in place of the handle while `siteHandle` is undefined), the `adh` command line and MCP, a "New site" button, the line "Or start from a template", and starter buttons for the Progress, Checklist, Run monitor and Status page templates, each named from the catalog.
- **list-create-buttons**: For a manager, "New site" MUST navigate to `{ kind: "new" }` and each starter to `{ kind: "new", templateKey }`. For a member, every one of them MUST be disabled inside an element titled "Only people who manage this workspace's sites can create one"; the member's "New site" MUST carry the accessible name "New site (Only people who manage this workspace's sites can create one)".
- **list-archived-card**: For a manager the pane MUST draw `ArchivedSitesCard` under the table or empty state, passing the pane's mutations; for a member it MUST NOT.

### The Archived card

- **archived-hidden-when-empty**: `ArchivedSitesCard` MUST draw nothing when there are no archived sites.
- **archived-fold**: The card MUST be a disclosure titled `Archived (<count>)`, folded by default, unfolded when it mounts with `open` true, unfolded again whenever `open` turns true, and never folded by `open` turning false.
- **archived-columns**: The card's table (accessible name "Archived sites") MUST show Site, Template, State, Archived (`archived <agoText of stateChangedAt>`, or `—` when it is null) and Deletes (a red trash icon with `deletes in <untilText of schedule.deletesAt>`, or `—` when it is null).
- **archived-activate**: Each row MUST offer an outline Activate button (accessible name `Activate <site name>`) that calls `setState(active)` and is disabled while a `setState` call for that site is pending.
- **archived-delete-confirm**: Each row's destructive Delete button (accessible name `Delete <site name>`) MUST clear the previous delete error and open a destructive confirm titled `Delete “<site name>”?` that says "Removes the page, its data, its logs and its files now. This cannot be undone."; confirming MUST call `remove` and close the confirm only on success; a failure MUST show in the confirm; Cancel MUST close it and clear the error.
- **archived-delete-after**: The card's foot MUST read "Archived sites are deleted after <N day(s)> · Change", with `…` for N until the ecosystem's settings load and Change disabled until then.
- **archived-delete-after-edit**: Change MUST open an inline form with a number input (accessible name "Days before an archived site is deleted", minimum 1, maximum 365, step 1) seeded with the current value, Save and Cancel. Save MUST be enabled only for a whole number from 1 to 365 while no save is pending, and MUST call `saveSettings({ archivedDeleteAfterDays })`, closing the form on success. A failed save MUST show its message in the form.

### The site view

- **view-by-role**: `SiteViewPane` MUST draw the managed view for a manager and the member view for a member.
- **view-title-hoist**: The pane's title row (the site's title, or the slug until it loads, with any controls right-aligned) MUST be hoisted into the detail header through `useDetailTitle` when the stack has one, and drawn as a heading at the top of the pane otherwise.
- **managed-read**: The managed view MUST read the site with `useManagedSite(ecosystemId, slug)` and draw `LiveSite` with the target `{ kind: "manager", ecosystemId, slug }`.
- **managed-controls**: Once the site has loaded, the managed view's title row MUST carry `SiteHeaderControls` for it.
- **managed-errors**: The managed view MUST show, under the header, the message of whichever of `setState`, `update` and `extend` failed most recently (by submission time). A read that fails with a status other than 404 MUST show its message in place of the banner and the page only when no site is cached; when a background refetch fails with the site still cached, the banner and `LiveSite` MUST stay on screen and the error MUST show inline above them.
- **missing-site**: A managed read that fails with 404, or a member's loaded list that has no site with the slug, MUST show "This site doesn't exist" with "It may have been deleted or renamed." and a "Back to Sites" button that navigates to the list.
- **member-view**: The member view MUST name the site from the visitor list (the same query the rail reads) with `ownerSiteAt(list, owner, slug)`, show no controls and no banner, and draw `LiveSite` with the target `{ kind: "visitor", owner, slug }`, where `owner` is that site's own `address.ecosystem` once the list names it and it has an `address`, and the workspace's handle otherwise. With an `onMoved` given, the member's rail and list MUST show every row of the list, so a site of another ecosystem that shares a slug with one of the workspace's own stays reachable: a row whose address is elsewhere (`pathElsewhere(row, owner)` not null) MUST open with `onMoved(path)`, from the rail (its rail id is that path, which starts with `/` and so never matches a slug) and from the list's Open action (the list pane's `onOpen`), and every other row opens its site view by slug; the list's rows are keyed by the site's id. With no `onMoved`, a row can open only by its slug below the workspace, so the rail and list MUST show one row per slug, `ownerSitesBySlug(list, owner)`: the workspace's own site when it holds the slug, else the first.
- **member-moved**: On a site view, with no `ecosystemId` and an `onMoved` given, `AdhSitesFeature` MUST read `useOwnerSites(workspaceSlug.toLowerCase())` and pick the site with `ownerSiteAt(list, owner, slug)` as **visitor-moved** does. When that `movedTo` is not null (a site of another ecosystem the workspace owns, asked for at the workspace's old address `/<workspace>/sites/<slug>`, which was every site's address before migration 0341), it MUST call `onMoved(movedTo)` once per address, however often the host redraws with a new `onMoved` (it MUST read the latest through a ref), and the detail panel MUST draw "Loading…" meanwhile. It MUST decide only from settled reads: not while the scope is loading, while the owner list has no answer or is re-reading (a write only invalidates it, so a stale cached list is served meanwhile), or, for a manager, while the managed or archived list is pending or re-reading. It MUST NOT call `onMoved`, nor draw that "Loading…", for a site the workspace itself holds (`ownerSiteAt` prefers it), for a manager whose managed or archived list holds the slug (those lists, not the owner list, know what the manager's ecosystem holds, including a site just created or renamed), on a list or any non-site view, or when `ecosystemId` is given; and with no `onMoved` it MUST NOT make that read.

### The header controls

- **state-control**: `SiteHeaderControls` MUST show the site's state as an outline button labelled Active, Inactive or Archived (accessible name `State: <label>`), toned green for active, orange for inactive and muted for archived, with a dot before the label except when inactive, opening a menu of Active ("accepts data"), Inactive ("refuses data pushes"), a separator, and Archive in red with the hint `deleted after <N day(s)>` (or "deleted later" until the settings load). The current state's row MUST show a check in place of its icon.
- **state-choose**: Choosing the current state MUST do nothing; choosing another MUST call `setState`, and choosing Archive MUST navigate to the list once the call succeeds.
- **visibility-control**: The visibility chip MUST be a menu trigger (accessible name `Visibility: <label>`) offering Ecosystem ("ecosystem members"), Hub ("anyone signed in") and Public ("anyone"), with a check on the current one. Choosing the current one MUST do nothing; choosing another MUST call `update` with `{ visibility }`.
- **lifespan-display**: The controls MUST show a clock icon and the site's `lifespanText`, in its tone, without wrapping.
- **extend-control**: Only on an active site, the controls MUST show an outline Extend menu offering "Restart the <span, singular> timer" (or "Restart the timer" when the inactivity timer is off), which calls `extend`, and, only when the inactivity timer is on, "Never go inactive", which calls `update` with `{ lifespan: { inactiveAfterMinutes: null } }`.
- **controls-busy**: While any of `setState`, `update` or `extend` is pending, the state, visibility and Extend triggers MUST be disabled.
- **edit-layout**: After the first vertical separator the controls MUST show a ghost extra-small "Edit layout" button (titled "Edit layout", with a layout icon) that navigates to the site's layout view.
- **settings-gear**: The controls MUST end with a ghost icon button titled and named "Site settings" that navigates to the site's settings, set after "Edit layout" and before the closing vertical separator.

### The inactive banner

- **banner-inactive**: Over an inactive site, `SiteStateBanner` MUST show a warning callout reading "This site is inactive. Data pushes are refused." followed by " It will be archived in <until>." when `schedule.archivesAt` is set.
- **banner-archived**: Over an archived site it MUST read "This site is archived." followed by " It will be deleted in <until>." when `schedule.deletesAt` is set.
- **banner-active**: Over an active site it MUST draw nothing.
- **banner-activate**: The banner MUST carry an Activate button that calls `setState(active)` and is disabled while a `setState` call is pending. It MUST share the view's mutations, so its failure shows under the header with the view's other errors.

### The settings

- **settings-manager-only**: For a member, `SiteSettingsPane` MUST show only "Only people who manage this workspace can change a site's settings.".
- **settings-load**: For a manager it MUST read the site with `useManagedSite`, draw the form whenever the site's data is present (so a failed refetch after a rename keeps the form), show "Loading…" while pending, "This site doesn't exist." with a "Back to Sites" link button for a 404, and the error's message (or "Couldn't load this site.") otherwise.
- **settings-title**: The title MUST read `<site name> · Settings` with an outline "Close settings" button, hoisted into the detail header when the stack has one.
- **settings-toolbar**: Discard and "Save changes" MUST sit in the detail toolbar through `ToolbarPortal`, both disabled while the form is unchanged or a save is pending; "Save changes" MUST also be disabled while the slug is reserved.
- **form-from-site**: The form MUST open with the site's title, slug, description, colour mode as the theme, visibility, `restartOnPush`, each timer's on/off from whether its minutes are null, and each timer's span from its minutes or 1440 (24 hours) when it is off.
- **form-seed**: The form MUST keep the site it was seeded from and diff against that seed, not the latest read, so a background refetch that brings someone else's change never turns an untouched field into an edit that would revert it.
- **patch-only-changes**: `patchFromForm` MUST return a body holding only the fields that differ from the seed site, and `undefined` when none differ. Title and slug MUST be compared and sent trimmed; a theme change MUST send `themeKey: "fishlamp"` with the chosen `colorMode`; a timer turned off MUST send `null`; `lifespan` MUST carry only its changed fields and be left out when none changed.
- **dirty-guard**: While the form has changes, the pane MUST register a rail exit guard (`useRailExitGuard`) and "Close settings" MUST open the unsaved-changes alert; Discard there MUST navigate to the site and Stay MUST close the alert. With no changes, "Close settings" MUST navigate to the site.
- **reserved-slug-refused**: When the patch would change the slug to one `isReservedSiteSlug` accepts, the slug field MUST show "This slug is reserved. Choose another." and be marked invalid, "Save changes" MUST be disabled, and Save MUST send nothing.
- **save**: Save MUST call `update` with the patch; on success it MUST re-seed the form from the saved site the backend returned (so a value the backend normalised leaves the form clean), and when the saved site's slug differs from the old one it MUST navigate to the new slug's settings.
- **discard**: Discard MUST clear the update error and re-seed the form from the current site.
- **slug-errors**: An update refused with code `slug_taken` MUST show "Another site already uses this slug. Choose another." under the slug field, and `slug_reserved` "This slug is reserved. Choose another.", marking the field invalid; any other update error MUST show its message above the form.
- **general-card**: The General card MUST hold Title (input), Slug (input prefixed by `agenticdeveloperhub.com/<site's address.ecosystem>/sites/`, falling back to `siteHandle`, then `…`, with the hint "Changing the slug changes the address. The old one stops working."), Description (two-row textarea) and Theme (radio group of "FishLamp · dark", "FishLamp · light" and "Follow the visitor").
- **access-card**: The Access card ("Who can open the site.") MUST hold `SiteVisibilityField` bound to the form's visibility.
- **lifespan-card**: The Lifespan card's description MUST be "When the site goes inactive and is archived." followed by the next sweep action from `nextSweepStep` ("It will be deleted in …", "It will be archived in …", "It now goes inactive in …" or "No timer is running."). It MUST hold `SiteLifespanFields`, fed the form's timers as a wire lifespan (a timer that is off as `null`) and writing back the on/off and the span, so a span turned off stays in the form.
- **files-card-placement**: The settings' right column MUST hold, in order, the Data card, the Files card and the Danger zone.
- **danger-zone**: The Danger zone MUST offer "Archive this site" (disabled when the site is already archived or a `setState` call is pending) and "Delete this site". Archive MUST confirm with "It stops serving and refuses data. You can activate it again for <N day(s)>." and close the confirm when the call settles, success or failure; a failure MUST show in the Danger zone. Delete MUST confirm with "Removes the page, its data, its logs and its files now. This cannot be undone.", show a failure in the confirm, and on success close the confirm and navigate to the list.

### The Data card

- **data-reads**: `SiteDataSection` MUST read the site's data documents and log streams through the manager target with `fetchSiteData` and `fetchSiteLogStreams`, cached under the site's own query key (`adhSitesKeys.site(...)` plus `"data"` or `"logs"`), so every Sites write, which invalidates every Sites read, refreshes them, and a delete or slug rename, which removes the old slug's site key, drops them by prefix.
- **data-summary**: The card MUST be headed "Data" with "What has been pushed to this site." followed by the total size of the documents (`formatBytes`) when there is at least one.
- **data-table**: The data table (accessible name "Data") MUST show Data key (mono), Type (the document's format), Size (`formatBytes`) and Last updated (`agoText`), with View and Clear actions named `View <key>` and `Clear <key>`.
- **data-states**: Each table MUST show "Loading…" while its read is pending, its error's message when the read fails, "No data pushed yet." or "No log streams yet." when it succeeded empty, and the table otherwise.
- **data-view**: View MUST open a dialog titled with the key that shows the value as pretty-printed JSON text in a `pre`, never as HTML; a value that cannot be serialised MUST show as its string form.
- **data-clear**: Clear MUST be disabled on a site that is not active, with the tooltip "Activate the site to clear its data"; on an active site it MUST open a destructive confirm titled `Clear <key>?` saying "Removes this data key from the site. The page shows it as empty until data is pushed again.", call `clearData` on confirm, close on success, show a failure in the confirm, and clear the error on Cancel.
- **log-table**: The log streams table (accessible name "Log streams") MUST show Stream (mono), Lines (`<lastSeq> line(s)`) and Updated (`agoText`), and MUST offer no Clear, since the backend has no route for it.

### The shared access fields

- **visibility-field**: `SiteVisibilityField` MUST be a radio group (accessible name "Access") of Ecosystem ("Only members of this ecosystem can open it."), Hub ("Anyone signed in to the hub can open it.") and Public ("Anyone on the internet can open it. No sign-in."), reporting the chosen visibility.
- **lifespan-fields**: `SiteLifespanFields` MUST hold a switch (accessible name "Make inactive after a time") and span select for "Make inactive after"; a nested switch for "Restart the timer whenever data is pushed" that is disabled while the inactivity timer is off; a switch ("Archive after a time inactive") and span select for "Archive after", followed by "inactive"; and the line "Archived sites are deleted after <N day(s)>.", with `…` until the ecosystem's Sites settings load. A span select MUST be disabled while its switch is off.
- **lifespan-kept-span**: A timer switched off MUST report `null` and keep showing its span; switched on again it MUST report the span it kept (1440 minutes when it opened off).
- **span-options**: A span select (`w-32`) MUST offer 1 hour, 6 hours, 24 hours, 3 days, 7 days and 30 days, plus the span that timer opened with, in order, when it is none of those, plus the current value when it is still missing, each named by `spanLabel`.

### The slug rules

- **slug-pattern**: A slug MUST match `^[a-z0-9](?:[a-z0-9-]{0,62}[a-z0-9])?$`: 1 to 64 lower-case letters, digits and hyphens, starting and ending with a letter or digit (`SITE_SLUG_PATTERN`, `SITE_SLUG_MAX`).
- **slug-reserved**: The slugs `settings`, `catalog`, `validate`, `address`, `new` and `archived` MUST be reserved (`RESERVED_SITE_SLUG_SET`, in `site-slug.ts`; `address` is the route of the ecosystem's address handle). The set MUST be built by spreading `RESERVED_SITE_SLUGS` from `sites-path.ts` and adding `settings`, `catalog`, `validate` and `address`, never by restating the grammar's own segments.
- **slug-from-title**: `siteSlugFromTitle(title)` MUST lower-case the title, turn each run of characters outside `[a-z0-9]` into one hyphen, trim hyphens from both ends, cut to 64 characters and strip a hyphen left at the cut, and give `site` when nothing is left. It MUST drop accented and non-Latin letters rather than fold them, as the backend does.
- **slug-unique**: A slug MUST be unique within its ecosystem, not across a workspace's ecosystems: the address names the ecosystem, so another ecosystem's site never takes a slug. The wizard checks only the slugs it has read (**taken-slugs**), and the backend's `slug_taken` catches the rest.
- **slug-problem**: `siteSlugProblem(slug, taken)` MUST give, checking in this order, "Use lower-case letters, digits and hyphens." for a slug the pattern refuses, "That address is reserved." for a reserved slug, "A site already uses that address." for a slug in `taken`, and `null` otherwise.

### The new site wizard

- **wizard-steps**: `NewSiteWizard` MUST be a dialog whose steps are Starting point, Name, Arrange, Access and lifespan, and Done, shown in a step track labelled "Starting point", "Name", "Arrange", "Access and lifespan" and "Done". Each step MUST carry its heading and line: "Choose a starting point" / "Pick a template, or choose Custom to arrange the page yourself (a template skips Arrange). You can change the layout later."; "Name" / "The title is shown on the page. The slug is its address."; "Arrange" / "For a Custom page: add elements from the left, order them in the middle, and set the selected one on the right."; "Access and lifespan" / "Who can open the site, and how long it stays live."; and "Done" / "<title> is live. Push data to it and the page updates.". On a phone the dialog MUST be a sheet.
- **wizard-fixed-size**: From `sm` up the dialog MUST keep one width and height on every step, from Starting point to Done; a step with more content than room MUST scroll up and down inside the dialog's body, and nothing in it MUST make the dialog scroll sideways. The step track MUST fit on one line.
- **wizard-initial-template**: Given an `initialTemplateKey` the catalog knows, the wizard MUST open on Name with that template chosen; an unknown key MUST be ignored and the wizard open on Starting point.
- **wizard-start**: The Starting point step MUST show `SiteTemplateGallery`, and Next MUST be disabled until a choice is made.
- **wizard-slug**: On Name, the slug MUST follow `siteSlugFromTitle(title)` until the slug field is edited by hand, and then keep what was typed. Its problem MUST be `siteSlugProblem` against the taken slugs, or "A site already uses that address." for a slug the server has refused as taken.
- **wizard-address**: The slug field MUST be prefixed by `<host>/<siteHandle>/sites/`, from the page's own origin read on the client, where `siteHandle` is the ecosystem's handle, never the workspace slug, and reads `…` while it is undefined. Under it, a good slug MUST read "Your site will be at <host>/<siteHandle>/sites/<slug> · ✓ available"; while `siteHandle` is undefined it MUST read only "✓ available", showing no address. A bad slug MUST show its problem as an error and mark the field invalid.
- **wizard-name-next**: Next on Name MUST be disabled while the title is blank or the slug has a problem, and MUST go to Arrange for Custom and to Access and lifespan for a template. The description is optional.
- **wizard-arrange**: The Arrange step MUST show `SiteArranger` over a document that starts empty. Next MUST be disabled while the page has no element or a check is running, reading "Checking…" while it runs. Next MUST check the document with `validateManagedSiteDocument`: a valid document MUST go to Access and lifespan; an invalid one MUST stay and list "The page can't be saved yet:" with each fault named `<Element name> (<id>)` (or "Page" when its pointer names no element) and its message, plus "More problems were found than are listed." when truncated. A failed check MUST show its message, or "Couldn't check the layout.".
- **wizard-access**: The Access and lifespan step MUST hold `SiteVisibilityField` and `SiteLifespanFields`, starting at Ecosystem with a 24-hour inactivity timer that restarts on push and a 24-hour archive timer.
- **wizard-back**: Back MUST walk the steps in reverse, skipping Arrange for a template.
- **wizard-create**: "Create site" MUST call `create` with the trimmed title, the slug, the visibility, the lifespan, the trimmed description only when it is not blank, and either the arranged `document` (Custom) or the `templateKey` (a template), never both. While it is pending both buttons MUST be disabled and Create MUST read "Creating…".
- **wizard-create-refused**: A create refused with code `slug_taken` MUST mark that slug taken and return to Name, where it shows as the slug's problem. Any other failure MUST show its message on the Access and lifespan step.
- **wizard-done**: Done MUST show code snippets labelled "Site address" (`createdSiteUrl`: the origin plus the created site's `address.path`, as the backend answered it; `/<siteHandle>/sites/<slug>` only when the answer carries none; and no snippet at all when the answer carries none and `siteHandle` is not known), "Set a value" (`sitePushCommands`'s `dataPut`) and, only when it is not null, "Append a log line" (`logAppend`), each wrapping its long lines inside its own box (`CodeSnippet` with `wrap`) and copying the whole command exactly; the line "Models can do the same through MCP: the hub's MCP server has the same set-data and append-log tools."; and a lifespan line: "This site stays active until you make it inactive." with no inactivity timer, "This site goes inactive <span> after its last data push." when it restarts on push, and "This site goes inactive <span> after it was created." otherwise. Its buttons MUST be an outline Settings and an Open site, each calling `onCreated` and then navigating to the new site's settings or page.
- **wizard-close**: Closing after the site was created MUST open the site. Before that, closing with anything entered (a title, a description, a slug edited by hand, or an element placed) MUST ask through the unsaved-changes alert, whose Discard calls `onClose`; with nothing entered it MUST call `onClose` at once.

### The template gallery

- **gallery-choices**: `SiteTemplateGallery` MUST be a radio group (accessible name "Starting point") with one tile per catalog template, then a Custom tile (key `custom`), laid out in one, two or three columns by width.
- **gallery-thumbnail**: Each template tile MUST show its name and a thumbnail that is a real `SiteRenderer` render of the template's document and sample data, laid out 640px wide and scaled to 0.4, inert and hidden from assistive technology. The Custom tile MUST show a dashed "+" in its place.
- **gallery-selected**: The chosen tile MUST be marked with a gold border and the raised surface.

### The arranger

- **arranger-columns**: `SiteArranger` MUST take a document, an `onChange` and the optional sample data, and MUST draw three columns, stacked below the `md` breakpoint, in sections named "Elements", "Page" and "Settings". It holds no document of its own: each accepted edit is reported through `onChange`, and an edit the rules refuse is never reported.
- **palette**: The Elements column MUST list the catalog's elements as chips grouped Text, Media, Data, Status and Layout. A chip MUST add its element into the selected element when that is a container that accepts the type, and at the end of the page otherwise; its title MUST be the element's description, plus " Adds into the selected <name>." when it adds into a container.
- **palette-refused**: A chip whose element cannot be added MUST be disabled with the title "The page already holds <maxElements> elements, the most it can.", "The top of the page already holds <maxRoot> elements, the most it can." or "This element cannot be added here.".
- **palette-drag**: A chip MUST be draggable, carrying its element type, and dropping it on the Page column's drop zone ("Drag an element here, or click one in the palette to add it at the end") MUST add the element at the end of the page.
- **page-rows**: The Page column MUST list every element in page order as a row indented 20px per depth, with a drag grip, a name button (pressed when selected) that selects it, a preview of its text, title or label, a chip naming its data key when it reads data, Move up and Move down, and a Remove button named `Remove <name>`. An empty container MUST show "Empty. Drag an element here, or select it and click one in the palette.".
- **page-count**: The Page column's heading MUST read `<n> element(s) · drag to reorder`, or `<n> of <maxElements> elements · drag to reorder` from 90% of the limit.
- **page-reorder**: Dragging a row MUST move it within its list or into another container or out to the top level, through `moveSiteElement`; Move up and Move down MUST shift it one place among its siblings.
- **arranger-selection**: An element just added MUST become selected, and removing the selected element, or the container holding it, MUST clear the selection.
- **settings-column**: The Settings column MUST show `SitePropEditor` for the selected element, keyed by its id, or "Select an element to edit its settings." when nothing is selected.

### The prop editor

- **prop-fields**: `SitePropEditor` MUST be headed by the element's catalog name (or its type) and show one field per catalog prop, labelled by the prop name split into words ("showPercent" reads "Show percent") with a red * and a hidden "(required)" for a required prop.
- **prop-kind**: The field MUST follow `sitePropKind`: a switch for `boolean`; a four-row text area for `longText`; a select for `enum` whose first option is "Default (<default>)" or "Not set"; a number input that ignores a value that is not finite for `number`; a five-row JSON field for `json`; and a one-line input for `text`. Clearing a field MUST delete the prop.
- **prop-json**: A JSON field MUST keep the text as typed, show the parse error as an alert, mark itself invalid, and write the value only when it parses.
- **prop-data-key**: A bindable prop MUST also show a "Data key" input (accessible name `<label> data key`, placeholder `/key`). Typing a key MUST write `{ "$data": "/<key>" }` (a leading `/` is added when missing) and hide the literal field; clearing it MUST put back the literal the prop held before. The key's hint MUST read "Reads <value> from this key." with the sample value at that pointer, cut to 80 characters, or the prop's description when the sample has none.
- **prop-remove**: The editor MUST end with a destructive "Remove element" button. An element the catalog does not know MUST show "The catalog does not know this element, so it has no settings here."; one with no props MUST show "This element has no settings.".
- **prop-kind-rules**: `sitePropKind` MUST give `enum` for a string with an enum; `longText` for a string whose `maxLength` is 2000 or more or whose name is `markdown`, `body`, `content` or `code`; `text` for any other string; `boolean` for a boolean; `number` for a number or integer; `text` for a choice of several scalar types that admits a string; and `json` for anything else.

### The document edits

- **edit-pure**: Every function in `site-document-edit.ts` MUST leave its input unchanged and return a new document, and MUST return the very same document when the edit is refused.
- **edit-rules**: The edits MUST hold to the catalog's rules: `maxElements` for the whole page, `maxRoot` for the top level, `maxChildren` and a container's own `max` and `only` for a container, and `maxDepth` for nesting containers.
- **edit-add**: `addSiteElement(doc, type, parentId)` MUST append an element of a type the catalog knows, where `canAddSiteElement` allows it, with the catalog's prop defaults deep-copied (a null default left out) and, for a container, no children; it MUST return the new id, the first unused `<type>-<n>` counting from 1, or `null` when refused.
- **edit-move**: `moveSiteElement(doc, id, toParentId, index)` MUST place the element at `index` counted after it leaves its old place, clamped to the list. It MUST refuse a move into itself or its own descendant, into an element that is not a container, and, when the parent changes, into a list that refuses the type or is full, or past `maxDepth`.
- **edit-shift-remove-set**: `shiftSiteElement` MUST swap the element with its neighbour, or do nothing at either end; `removeSiteElement` MUST remove the element and every descendant; `setSiteElementProp` MUST set a prop, and delete it when the value is `undefined`.
- **edit-rows**: `siteElementRows` MUST list the elements in draw order, depth first, each with its id, type, depth, parent, index and sibling count, skipping an id that is missing or met twice.
- **edit-pointers**: `siteElementDataKey` MUST give the first binding's pointer, `log: <stream>` for a log-stream element, or `null`. `siteElementAtPointer` MUST give the element a validator pointer lands in (`/elements/<id>`, unescaped, or `/root/<n>`), or `null`.

### The push commands

- **push-target**: `sitePushCommands({ ecosystemId, slug, document })` MUST be built from the new site alone (its ecosystem, slug and page), never from a template's sample data, and MUST address the site as `-E <ecosystemId> <slug>`, each a shell word, single-quoted unless it is made only of letters, digits and `_./:@%+=-`.
- **push-data**: `dataPut` MUST read `adh sites data put <target> <key> '<json>'`, where the key is the first segment of the first `$data` pointer in page order (unescaped), or `<key>` when the page reads no data, single-quoted for a POSIX shell. The JSON is a placeholder shaped by the bound prop's catalog schema, so it shows what to fill in: `"<text>"` for a string or anything untyped, `0` for a number, `false` for a boolean, the first value of an `enum`, the first branch of an `anyOf` or `oneOf`, an object with each `required` member (or one `"<key>"` member for a free-form map, else `{}`), and an array of one item when its items are described (`minItems` when that is more, at most 5; else `[]`). It is nested under the pointer's later tokens, or `{}` when the page reads no data. The command writes the whole value at the key, so the JSON MUST carry a placeholder for every binding under that key, in page order, each at its own pointer; the first binding to claim a place keeps it, and a later one that needs a different shape there is left out. An index token (`0`, or digits with no leading zero, up to 99) makes an array with the value at that index and `null` before it; any other token, a leading zero or a larger index included, makes an object member.
- **push-markdown**: When the first binding is a `markdown` element bound to a whole key, `dataPut` MUST instead read `adh sites data put <target> <key> --markdown <<'EOF'`, then `# <heading>`, a blank line, `<your Markdown>` and `EOF`, each on its own line, so the value carries real line breaks.
- **push-log**: `logAppend` MUST read `adh sites log append <target> <stream> "Started"` for the first log-stream element in page order, and be `null` when the page has none.

### The layout view

- **layout-manager-only**: For a member, `SiteLayoutPane` MUST show only "Only people who manage this workspace can change a site's layout.".
- **layout-load**: For a manager it MUST read the site with `useManagedSite`, showing "Loading…" while pending, "This site doesn’t exist" with "It may have been deleted or renamed." for a 404, and "Couldn’t load this site" with the error's message otherwise, each with a "Back to Sites" button.
- **layout-draft**: The draft MUST start as a copy of the site's document, or an empty document when it has none that can be read, and MUST be shown in `SiteArranger` with the sample data of the site's template.
- **layout-title**: The title MUST read `<site name> · Layout` with an outline "Close layout" button, hoisted into the detail header when the stack has one.
- **layout-dirty**: While the draft differs from where it started, the pane MUST register a rail exit guard, and "Close layout" MUST open the unsaved-changes alert, whose Discard navigates to the site; with no changes it MUST navigate to the site.
- **layout-save**: Save, in the detail toolbar, MUST be disabled while nothing has changed or a check or save is running, and read "Checking…" while it checks. It MUST check the draft with `validateManagedSiteDocument` and, when it passes, call `update` with `{ document }` only, leaving the site's template key alone, then navigate to the site. A failing check MUST send nothing and list "The layout can't be saved yet:" with `<Element name> (<id>): <message>` per fault and "There are more problems than these." when truncated.
- **layout-discard**: Discard MUST be disabled while a save is pending, and MUST reset the update and navigate to the site without a request.

### The Files card

- **files-read**: `SiteFilesSection` MUST read the site's files with `useManagedSiteFiles`, and be headed "Files" with "Images and documents the page can show or link to." followed by ` <n> file(s) · <size>.` once the list has loaded.
- **files-dropzone**: On an active site the card MUST offer a drop zone reading "Drop files here, or choose files" and "Images, PDF, text · up to 25 MB each", holding a hidden multi-file input (accessible name "Choose files") that accepts `SITE_FILE_ACCEPT`. On a site that is not active it MUST read "Activate the site to add files" and take no files.
- **files-accept**: `siteFileProblem` MUST refuse a file over 25 MB with "<name> is over 25 MB." before looking at its type, then a file that is not an image, a PDF, text, or named `.md`, `.csv` or `.json` with "<name> isn't an image, PDF or text file.". A refused file MUST become an error row at once and never be uploaded.
- **files-content-type**: `siteFileContentType` MUST answer the browser's own type when the accept rules take it on its own (an image, text or PDF type), otherwise the type the file's extension stands for: `.md` `text/markdown`, `.csv` `text/csv`, `.json` `application/json`, matched without regard to case; for a file the rules refuse it MUST answer `undefined`.
- **files-upload**: Each accepted file MUST upload through `uploadFile`, passing `siteFileContentType(file)` as `contentType` so a file accepted by its name is not stored untyped, with a row showing a progress bar (accessible name `Uploading <name>`) and a Cancel button (`Cancel <name>`) that aborts it; an aborted upload's row MUST be dropped. Leaving the card MUST abort every upload still running.
- **files-refusals**: A failed upload MUST keep an error row with a Dismiss button (`Dismiss <name>`), reading for the refusal code: `file_too_large` "<name> is larger than a site allows for one file."; `quota_exceeded` "<name> would put this site over its storage limit."; `too_many_files` "This site already holds as many files as it can."; `site_not_active` "The site isn't active. Activate it to add files."; `invalid_file_path` "<name> has a name a site can't use. Rename it and try again."; otherwise the error's message, or "Couldn't upload <name>.".
- **files-table**: The files table (accessible name "Files") MUST show a thumbnail (the image itself for an image, a document icon otherwise), Name (the last segment of the path, with the path beneath in mono), Size (`formatBytes`), and actions: a copy button (`Copy reference <path>`) that copies the path and a Delete button (`Delete <name>`). The card MUST show "Loading…", the read's error, or "No files yet." in place of the table when those apply.
- **files-delete**: Delete MUST open a destructive confirm titled `Delete <name>?` saying "Removes the file from the site. A page that shows or links to it shows nothing there.", call `deleteFile` on confirm, close on success, show a failure in the confirm, and reset on Cancel. Delete MUST work in any state of the site.

## Appearance

- **Corner radius**: Settings and Data cards `rounded-xl`; theme choices `rounded-lg`; code spans `rounded`; the visibility trigger `rounded-full`.
- **Padding**: Every pane `p-6`; settings and Data cards `p-4`; theme choices `p-2.5`.
- **Font**: Pane headings `text-lg font-semibold`; card headings `text-sm font-semibold`; table and card captions `text-xs`; slugs, data keys and stream names in the mono face.
- **Background**: Cards `bg-apt-bg`; code spans and the JSON viewer `bg-apt-surface-2`; the state control's face `bg-apt-green/15` when active and `bg-apt-orange/15` when inactive.
- **Foreground/Text**: Primary text `text-apt-text`, secondary `text-apt-text-muted`, tertiary `text-apt-text-dim`; lifespan tones as in **tone-colours**; the Deletes column, Archive menu row and Danger zone heading `text-apt-red`; Activate row actions `text-apt-green`.
- **Border**: Cards `border-apt-border`; the Danger zone `border-apt-red/40`; the Archived card's foot `border-t border-apt-border`; the chosen theme option `border-apt-gold`; the slug field `border-apt-red` while it carries a slug error.
- **Shadow**: None of its own; dialogs and menus use the `@adh-sdk/ui` components' own.
- **Min/Max size**: The Site column `minmax(10rem, 2fr)`; the data key and stream columns `minmax(7rem, 2fr)`; the span select `w-32`; the days input `w-20`; the JSON viewer `max-h-[60vh]`; the settings grid is two columns from the `lg` breakpoint and one below it. The wizard dialog keeps one size on every step, from Starting point to Done: `min(60rem, 100vw - 2rem)` wide and `min(46rem, 90dvh)` high from `sm` (a sheet below it); the step track and header sit above a `DialogBody` that scrolls up and down, never sideways, and the footer sits below it. The step track fits on one line at that width. The arranger's columns are `minmax(0, 13rem)`, `minmax(0, 1fr)` and `minmax(0, 17rem)` from `md`; a gallery thumbnail frame is `h-28`.

All colours are the family's `apt-*` tokens; the feature sets no raw colour. Badges, buttons, menus, dialogs, tables, the disclosure, switches, radio groups, inputs, selects and the callout are the `@adh-sdk/ui` components.

## States

| State | Appearance change |
|-------|------------------|
| Default | The list, wizard, site view, layout or settings the path names |
| Pressed | Delegated to the `@adh-sdk/ui` buttons and menu items |
| Disabled | "New site" and the template starters for a member, with the managers-only tooltip; row actions while that site's `setState` is pending; header triggers while any write is pending; Clear on a site that is not active; Save and Discard while the form is unchanged or saving, and Save while the slug is reserved; wizard Next until its step is complete and while a check runs; wizard buttons while creating; refused palette chips; layout Save while unchanged or busy; the Files drop zone on a site that is not active |
| Focused | Delegated to the `@adh-sdk/ui` components; the visibility trigger draws `focus-visible:ring-2 ring-apt-gold/40` |
| Loading | "Loading…" in the detail panel, the rail's empty label, the settings and layout panes, and the Data and Files cards; the rail level shows busy while fetching; "Checking…" while a layout is validated; "Creating…" while a site is created; a progress bar per upload |
| Empty | "No sites yet" with the starters; "Nothing to see here" in the visitor list; "No data pushed yet." and "No log streams yet." in the Data card; "No files yet." in the Files card; an empty arranger page with its drop zone; the Archived card draws nothing |
| Error | The scope and list error states; write errors above the list table (under the empty state when there are no live sites), a failed refetch inline over a still-drawn site, under the site header, above the settings form, in the Danger zone and inside confirms; the slug's problem on Name; layout faults on Arrange and in the layout view; an upload's error row; a JSON field's parse error |
| Missing | "This site doesn't exist" with Back to Sites; for a visitor, "This site is not available" (with Sign in when signed out), the same as a site the visitor may not see |
| Inactive / Archived site | The warning banner with Activate over the site; Extend hidden; Clear disabled |

## Accessibility

- Tables carry accessible names: "Sites", "Archived sites", "Data", "Log streams", "Files".
- Every icon-only button has an accessible name that names the site or key it acts on (`Open <site>`, `Archive <site>`, `View <key>`, `Clear <key>`, "Site settings"); every decorative icon is `aria-hidden`.
- Disabled buttons whose reason matters carry their tooltip on a wrapping element, because a disabled button receives no pointer events.
- Menu triggers announce the current value: `State: <label>`, `Visibility: <label>`.
- Settings fields are labelled: inputs through `Label htmlFor`, the radio groups by `aria-label` ("Theme", "Access", "Starting point"), each switch and span select by its own `aria-label`; the slug fields set `aria-invalid` when refused and `aria-describedby` to their hint.
- The arranger's columns are sections named "Elements", "Page" and "Settings"; each row's name button reports its selection with `aria-pressed`; drag has a keyboard path in Move up, Move down and the palette's click-to-add; each prop's data key input is named `<label> data key`; a required prop's * is hidden and "(required)" read instead.
- The gallery's tiles are radio items; each thumbnail is `inert` and `aria-hidden`, so the tile reads as its name.
- Each upload row names its progress bar `Uploading <name>` and its buttons `Cancel <name>` and `Dismiss <name>`; the Files drop zone sets `aria-disabled` on a site that is not active.
- Destructive acts go through `AlertModal` confirms; leaving a changed form goes through `UnsavedChangesAlert`.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. Whether `text-apt-green` on `bg-apt-green/15` and `text-apt-orange` on `bg-apt-orange/15` (the state control), and the `text-apt-text-dim` captions, meet WCAG AA contrast in both themes cannot be read from the source; a measurement of the resolved token values in the light and dark themes would settle it.
- The visitor view: the site list is a list named "Sites" whose cards open through a button named by the site's title (stretched over the card); the owner is a level-2 heading; one site's bar is a navigation landmark named "Site" with its `/` separator hidden; the not-available lock icon is `aria-hidden`, and Sign in is a real link.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| adh-sites-001 | parse-list, path-of | `parseSitesPath([])`; `sitesPathOf({ kind: "list" })` | `{ kind: "list" }`; `[]` (sites-path.test.ts "parses", "round-trips") |
| adh-sites-002 | parse-archived | `parseSitesPath(["archived", "extra"])` | `{ kind: "list", archived: true }` (sites-path.test.ts "ignores segments past the second") |
| adh-sites-003 | parse-settings, parse-drop-empty | `parseSitesPath(["release-train", "settings", "extra"])` | `{ kind: "settings", slug: "release-train" }` |
| adh-sites-004 | parse-site | `parseSitesPath(["release-train", "logs"])` | `{ kind: "site", slug: "release-train" }` |
| adh-sites-005 | parse-drop-empty | `parseSitesPath(["", "release-train", ""])`; `parseSitesPath([""])` | `{ kind: "site", slug: "release-train" }`; `{ kind: "list" }` |
| adh-sites-006 | until-floor, duration-unit | `untilText` at now+12 s, now−5 min, now+1 h, now+(1 day − 1 s), now+5 days 23 h | `1 min`, `1 min`, `1 h`, `23 h`, `5 days` (site-time.test.ts) |
| adh-sites-007 | ago-text | `agoText` at now−12 s, now+3 s, `null` | `12 s ago`, `0 s ago`, `—` |
| adh-sites-008 | lifespan-text | schedule with only `deletesAt` = now+5 days; with none set | `{ text: "deletes in 5 days", tone: "danger" }`; `{ text: "no timer", tone: "dim" }` |
| adh-sites-009 | span-label | `spanLabel(1440)`, `spanLabel(4320)`, `spanLabel(90)`, `spanLabel(1440, { singular: true })` | `24 hours`, `3 days`, `90 minutes`, `24 hour` |
| adh-sites-010 | patch-only-changes | `patchFromForm(site, formFromSite(site))`; title `" Narratives run "` on a site titled "Narratives run" | `undefined`; `undefined` (site-settings-form.test.ts) |
| adh-sites-011 | patch-only-changes | form theme `light` on a `dark` site | `{ themeKey: "fishlamp", colorMode: "light" }` |
| adh-sites-012 | form-from-site, patch-only-changes | site with every timer null, form `inactiveOn: true` | `{ lifespan: { inactiveAfterMinutes: 1440 } }` |
| adh-sites-013 | span-options | `spanOptionsFor(90)`; `spanOptionsFor(null)` | `[60, 90, 360, 1440, 4320, 10080, 43200]`; `[60, 360, 1440, 4320, 10080, 43200]` |
| adh-sites-014 | row-actions-manager | manager list with one active and one inactive site | active row has Deactivate, inactive row has Activate (SitesListPane.test.tsx) |
| adh-sites-015 | row-actions-member, list-columns | member list | rows offer only Open; no Lifespan column |
| adh-sites-016 | list-heading | three sites, two active, one inactive | `3 sites · 2 active · 1 inactive` |
| adh-sites-017 | archived-fold | manager, `archivedOpen` false, then the `["archived"]` path | folded `Archived (N)`; unfolded on the archived path |
| adh-sites-018 | archived-delete-confirm | Delete on an archived row | confirm opens; `remove` is called only after Confirm |
| adh-sites-019 | state-choose | header state menu, choose Archive; call succeeds | `setState({ slug, state: "archived" })`, then navigate to `{ kind: "list" }` (SiteViewPane.test.tsx) |
| adh-sites-020 | extend-control | active site with an inactivity timer; inactive site | Extend with "Restart the … timer" and "Never go inactive"; no Extend |
| adh-sites-021 | banner-inactive, banner-activate, banner-active | inactive site; Activate pressed; active site | banner shown, `setState({ state: "active" })`; no banner |
| adh-sites-022 | managed-errors | a failed write | its message shown under the header |
| adh-sites-023 | member-view | member opens a site | title and visitor `LiveSite`, no controls |
| adh-sites-024 | save, patch-only-changes | settings: change only the title, Save | `update` called with `{ title }` only (SiteSettingsPane.test.tsx) |
| adh-sites-025 | slug-errors | update refused with code `slug_taken` | "Another site already uses this slug. Choose another." under the slug field |
| adh-sites-026 | data-clear | inactive site's data row; active site's Clear then Confirm | Clear disabled; `clearData({ slug, key })` |
| adh-sites-027 | settings-manager-only | member opens settings | "Only people who manage this workspace can change a site's settings." |
| adh-sites-028 | reserved-slugs | `RESERVED_SITE_SLUGS`; `isReservedSiteSlug` of `"archived"`, `"new"`, `"settings"`, `"release-train"` | `["archived", "new"]`; `true`, `true`, `false`, `false` (sites-path.test.ts "reserved slugs") |
| adh-sites-029 | reserved-slug-refused, slug-errors | settings: change the slug to `archived` | "This slug is reserved. Choose another." under the slug field, "Save changes" disabled, `update` not called (SiteSettingsPane.test.tsx "refuses the reserved slug %s under the slug field and keeps Save off") |
| adh-sites-030 | next-sweep-step | schedule with `deletesAt` and `archivesAt` set; with only `inactivatesAt`; with none | `{ act: "delete", at: deletesAt }`; `{ act: "inactivate", at: inactivatesAt }`; `null` (site-time.test.ts "nextSweepStep") |
| adh-sites-031 | managed-errors | managed view with the site cached, then a refetch fails with a 500 | banner and `LiveSite` stay; the error's message shows inline (SiteViewPane.test.tsx "keeps the banner and the live site when a refetch fails with the site cached") |
| adh-sites-032 | list-error | manager with no live sites; the Archived card's Activate fails | the message shows under the "No sites yet" empty state, above the Archived card (SitesListPane.test.tsx "shows a failed Archived Activate under the empty state when there are no live sites") |
| adh-sites-033 | form-seed | settings form open and unchanged; a refetch brings another manager's title change | form stays clean, Save disabled; Discard re-seeds the form with the new title (SiteSettingsPane.test.tsx "stays clean when a refetch brings another manager's change, and Discard re-seeds from it") |
| adh-sites-034 | parse-new, parse-layout, path-of | `["new"]`, `["new", "run-monitor"]`, `["release-train", "layout"]`; `sitesPathOf({ kind: "new", templateKey: "" })` | `{ kind: "new" }`, `{ kind: "new", templateKey: "run-monitor" }`, `{ kind: "layout", slug: "release-train" }`, each round-tripping; `["new"]` (sites-path.test.ts) |
| adh-sites-035 | parse-drop-empty | `["new", "run-monitor", "extra"]`; `["release-train", "layout", "extra"]` | `{ kind: "new", templateKey: "run-monitor" }`; `{ kind: "layout", slug: "release-train" }` ("ignores segments past the template key") |
| adh-sites-036 | slug-from-title | "Narratives Run"; "  Release -- train! (v2) "; "Café menu"; 63 a's, a space and 16 b's; "" and "日本語" | `narratives-run`; `release-train-v2`; `caf-menu`; 63 a's; `site` (site-slug.test.ts) |
| adh-sites-037 | slug-problem, slug-reserved | "Release", "-release", 65 x's; each reserved slug; "release-train" when taken; "narratives-run" | "Use lower-case letters, digits and hyphens."; "That address is reserved."; "A site already uses that address."; `null` |
| adh-sites-038 | push-target, push-data, push-log | the Run monitor template at `eco-123` / `narratives-run` | `adh sites data put -E eco-123 narratives-run status '"<text>"'`; `adh sites log append -E eco-123 narratives-run main "Started"` (site-push-commands.test.ts) |
| adh-sites-039 | push-data | a badge bound to `/stats/tokens/value`; a badge bound to `/items/0`, to `/items/3`, to `/years/01` and to `/rows/100000`; a progress bar bound to `/progress`; the Status page template; a page with no binding | `… dash stats '{"tokens":{"value":"<text>"}}'`; `… s items '["<text>"]'`, `'[null,null,null,"<text>"]'`, `… years '{"01":"<text>"}'` and `… rows '{"100000":"<text>"}'`; `… custom progress '{"done":0,"total":0}'` and `logAppend` null; `… s alert '{"text":"<text>","title":"<text>"}'`; `… hello <key> '{}'` (site-push-commands.test.ts) |
| adh-sites-040 | files-accept | an image, a PDF and a text file; `notes.md` with no type; a zip; exactly 25 MB and a byte more; an oversized zip | accepted; accepted; "isn't an image, PDF or text file."; accepted, then "is over 25 MB."; the size named first (site-file-accept.test.ts) |
| adh-sites-041 | prop-kind-rules | a one-line string; a `maxLength` 2000 string and one named `markdown`; string-or-number; an enum, a boolean, a number; an array, an object, a choice admitting one | `text`; `longText`; `text`; `enum`, `boolean`, `number`; `json` (site-prop-kind.test.ts) |
| adh-sites-042 | edit-add, edit-pure | `addSiteElement` of a known type at the top level; into a container; refused | appended with the catalog defaults, the input untouched; added to the container's children; the same document and a `null` id (site-document-edit.test.ts) |
| adh-sites-043 | edit-rules | adds past a container's `only`, its `max`, `maxRoot`, `maxElements`, and a container past `maxDepth` | refused each time; a leaf at that depth is still accepted |
| adh-sites-044 | edit-move | reorder within a list; an index past the end; into a container and back out; into itself or a descendant; past `maxDepth` | moved; clamped; moved; refused; refused |
| adh-sites-045 | edit-rows, edit-pointers | a nested template; a missing id and a repeated id; `/elements/<id>`, `/root/<n>` and an escaped id token | rows in page order with depth, parent, index and siblings; both skipped; the element each lands in |
| adh-sites-046 | new-view, wizard-start | a manager at `["new"]`; a member at `["new"]` | the wizard over the list, on Starting point; the list only (AdhSitesFeature.new.test.tsx) |
| adh-sites-047 | wizard-initial-template | a manager at `["new", "progress"]` | the wizard opens on Name with Progress chosen |
| adh-sites-048 | level-selection, detail-route-view | `[slug, "layout"]` | the layout pane, with the slug selected in the rail |
| adh-sites-049 | new-site-tool | New site in the rail for a manager; for a member | navigates to `["new"]`; disabled |
| adh-sites-050 | wizard-name-next, wizard-access, wizard-create, wizard-done | a template walked through Name and Access, then Create | Arrange skipped; `create` sent `templateKey` and no `document`; Done shows the snippets (NewSiteWizard.test.tsx) |
| adh-sites-051 | wizard-arrange, wizard-create | Custom: an element placed, the check passes, Create | `validateManagedSiteDocument` called; `create` sent `document` and no `templateKey` |
| adh-sites-052 | wizard-arrange | Custom with a check that returns faults | stays on Arrange and names the element at fault |
| adh-sites-053 | wizard-slug, wizard-name-next | a title whose slug is taken | Next disabled |
| adh-sites-054 | wizard-create-refused | `create` refused 409 `slug_taken` | back on Name with "A site already uses that address." |
| adh-sites-055 | wizard-close | a title typed, then close | the unsaved-changes alert opens |
| adh-sites-056 | palette, arranger-selection | a palette click; with a container selected | a row added and the document reported; the element added inside the container (SiteArranger.test.tsx) |
| adh-sites-057 | page-reorder, arranger-selection | Move down; Remove on the selected row | the order reported swapped; the row and its selection gone |
| adh-sites-058 | prop-data-key | type a prop, type a data key, clear the key | the literal written; `{ "$data": "/<key>" }` written; the literal written back |
| adh-sites-059 | prop-json | invalid then valid JSON in a JSON field | only the valid value is reported |
| adh-sites-060 | layout-save | edit, Save, the check passes | `update` called with `{ document }` only, then the site (SiteLayoutPane.test.tsx) |
| adh-sites-061 | layout-save | Save with a check that returns faults | the faults listed, no `update` |
| adh-sites-062 | layout-discard | Discard after an edit | navigates to the site with no request |
| adh-sites-063 | layout-manager-only | a member at `[slug, "layout"]` | "Only people who manage this workspace can change a site's layout." |
| adh-sites-064 | edit-layout | Edit layout in the header controls | navigates to `{ kind: "layout", slug }` |
| adh-sites-065 | files-table | a list with an image and a PDF; an empty list; Copy reference | name over path, size, and an image thumbnail; "No files yet."; the path copied (SiteFilesSection.test.tsx) |
| adh-sites-066 | files-dropzone, files-accept | an inactive site; a refused file dropped | "Activate the site to add files"; an error row and no `uploadFile` |
| adh-sites-067 | files-upload, files-refusals | an accepted file; a refusal `quota_exceeded` | `uploadFile` with a progress row; "<name> would put this site over its storage limit." |
| adh-sites-068 | files-delete | Delete, then Confirm | `deleteFile({ slug, fileId })` only after the confirm |
| adh-sites-069 | list-empty, list-create-buttons | a manager with no sites; a member with none | starters that open the wizard with their template; starters disabled (SitesListPane.test.tsx) |
| adh-sites-070 | visitor-list, visitor-owner-name, visitor-owner-avatar | `AdhSitesVisitorFeature` at `[]` for `mikefullerton`, the principal found as "Mike Fullerton", an owner list with two active sites and an inactive "Asleep" | heading "Mike Fullerton", `@mikefullerton · Sites`, a card per active site with its description; no "Asleep"; clicking "My Adventures changelog" navigates to `["changelog"]` (visitor-feature.test.tsx "draws the owner's header and a card per active site, and a card opens its site") |
| adh-sites-071 | visitor-list-states | the same owner with no site the visitor may see | "Nothing to see here" and "Mike Fullerton has no public sites right now." ("says there is nothing to see when the owner has no sites the visitor may see") |
| adh-sites-072 | visitor-owner-name | the principal not found, no sites | heading "@mikefullerton" and "@mikefullerton has no public sites right now." ("names the owner by handle when the principal is not found") |
| adh-sites-073 | visitor-site-bar, visitor-live | path `["stenographer-status"]`, the list holding that site | navigation "Site" with the owner and the site's title; `LiveSite` given `visitor:mikefullerton/stenographer-status`; the owner button navigates to `[]` ("draws the slim bar with the owner and the site's title over the live page") |
| adh-sites-074 | visitor-site-bar | path `["narratives-run"]`, the list without it | the bar reads `narratives-run` ("names the site by its slug when the list does not have it") |
| adh-sites-075 | visitor-live, visitor-not-available, visitor-sign-in | the live feed gone; no token; `signInHref` `/sign-in?next=here` | "This site is not available" with its description, and a "Sign in" link to `/sign-in?next=here` ("draws not available with Sign in for a signed-out visitor when the site is gone") |
| adh-sites-076 | visitor-sign-in | the live feed gone; a token held | "This site is not available" and no "Sign in" link ("draws not available without Sign in for a signed-in visitor") |
| adh-sites-077 | visitor-routes | paths `["narratives-run", "settings"]`, `["narratives-run", "layout"]`, `["new"]`, `["archived"]` | "This site is not available"; no live page and no "Site" navigation ("draws not available at %j") |
| adh-sites-078 | visitor-owner-name | `usePublicPrincipal` found `mikefullerton`, then rerendered with `fishlamp` whose lookup is pending | the rerender answers loading, no render pairs `fishlamp` with Mike's principal; the org answers once it settles (adh usePublicPrincipal.test.tsx "answers loading on the very render a slug changes, never the previous slug’s principal") |
| adh-sites-079 | named-ecosystem-scope | `ecosystemId` `eco-product`, workspace lookup says member (`canManage` false); paths `[]` and `["new"]` | the manager list reads `eco-product`, never the workspace's `eco-1`; `["new"]` draws the wizard ("lists the named ecosystem's sites, not the workspace's"; "opens the new site wizard there, as its manager, even where the workspace says member") |
| adh-sites-080 | site-handle, wizard-address | the wizard with `siteHandle` `acme-docs` in a workspace `acme`; Name step, a title entered | the prefix reads `<host>/acme-docs/sites/`; no `/acme/sites/` address shows (NewSiteWizard.test.tsx "names the ecosystem, not the workspace, in the address prefix") |
| adh-sites-081 | wizard-address | the wizard with `siteHandle` undefined; a title entered | no "Your site will be at" line; "✓ available" still shows (NewSiteWizard.test.tsx "shows no address until the ecosystem's handle is known, and still says the slug is available") |
| adh-sites-082 | wizard-done | Create answered with `address.path` `/acme-docs/sites/narratives-run` | Done's "Site address" reads `<origin>/acme-docs/sites/narratives-run` |
| adh-sites-083 | site-handle, list-empty | `ecosystemId` `eco-product` given; the ecosystem's address read answers handle `acme-product`; no sites | `useSiteEcosystemAddress` asked for `eco-product`; the empty state names `agenticdeveloperhub.com/acme-product/sites/<name>`, never `acme` (AdhSitesFeature.new.test.tsx "shows the named ecosystem's handle in the address, never the workspace's") |
| adh-sites-084 | site-handle, list-empty | the same, the handle not read yet | the empty state names `agenticdeveloperhub.com/…/sites/<name>` ("shows no handle while the named ecosystem's is still being read") |
| adh-sites-085 | general-card | settings for a site whose `address.ecosystem` is `narratives` | the slug prefix reads `agenticdeveloperhub.com/narratives/sites/` (SiteSettingsPane.test.tsx "shows the address prefix from the site's own address, which names its ecosystem") |
| adh-sites-086 | slug-reserved | `RESERVED_SITE_SLUG_SET` sorted | `["address", "archived", "catalog", "new", "settings", "validate"]` (site-slug.test.ts) |
| adh-sites-087 | visitor-moved | owner `mikefullerton`, path `["narratives-run"]`, the site the feed answers for the address has `address.ecosystem` `narratives` | `onMoved("/narratives/sites/narratives-run")` (visitor-feature.test.tsx "tells the host the address the site has now") |
| adh-sites-088 | visitor-moved | the row's address names `mikefullerton`; then the list view with a row at another ecosystem | `onMoved` not called either time ("says nothing when the site is asked for at its own address", "says nothing on the list, whatever addresses its sites have") |
| adh-sites-089 | visitor-moved | a site at another address, no `onMoved` given | the live site draws ("draws without an onMoved, as a host that does not redirect mounts it") |
| adh-sites-090 | member-moved | workspace `acme`, a member, path `["narratives-run"]`, the owner list's only row has `address.ecosystem` `acme-docs`, `onMoved` given; then a rerender with the same props | `onMoved("/acme-docs/sites/narratives-run")` once, the list read for `acme`, and "Loading…" drawn (AdhSitesFeature.new.test.tsx "tells the host the address of a site of another ecosystem at the workspace's path, once") |
| adh-sites-091 | member-moved | `workspaceSlug` `Acme`, the same row | the owner list is read for `acme` and `onMoved` is called with the address ("reads the workspace handle lower-cased") |
| adh-sites-092 | member-moved | the row's address names `acme`; then the list view with a row at another ecosystem | `onMoved` not called, no "Loading…" ("says nothing for the workspace's own site", "says nothing on the list, whatever addresses its sites have") |
| adh-sites-093 | member-moved | `ecosystemId` `eco-product` given with a row at another ecosystem and `onMoved` | `onMoved` not called and no owner list is read ("says nothing when the host named the ecosystem") |
| adh-sites-094 | member-moved | a manager at `["narratives-run"]`, no `onMoved` | no owner list is read ("reads no owner list without an onMoved") |
| adh-sites-095 | member-moved | a member, the owner list's only row at `acme-docs` while the list is re-reading; then settled; then re-reading and settled again | `onMoved` not called while it re-reads, then called once in all (AdhSitesFeature.new.test.tsx "waits for the owner list to settle, and tells the address once across re-reads") |
| adh-sites-096 | member-moved | a manager whose managed list holds the slug, the owner list's row at `acme-docs`, the archived list read and empty | `onMoved` not called, no "Loading…" ("never sends a manager away from a site their own lists hold, whatever the owner list says") |
| adh-sites-097 | visitor-moved | path `["docs"]`, the visitor list's only `docs` row at `narratives`, the feed answers no site (the owner's own `docs` is hidden from the reader) | `onMoved` not called, "This site is not available", the bar names `docs` (visitor-feature.test.tsx "does not send the reader to a twin when the backend does not answer it for this address") |
| adh-sites-098 | visitor-moved | the list view with `docs` at `narratives` and `docs` at `mikefullerton`, no `onMoved` | one card, "The workspace docs", which opens `navigate(["docs"])` ("without an onMoved lists one card per slug, the one its slug opens") |
| adh-sites-099 | member-view | a member at `[]` with `onMoved`, the list holding `narratives-run` at `acme` ("Workspace run") and at `acme-docs` ("Docs run") | both rows shown; Open and the rail row of "Docs run" call `onMoved("/acme-docs/sites/narratives-run")`, those of "Workspace run" `navigate(["narratives-run"])` (AdhSitesFeature.new.test.tsx "lists both of a member's sites that share a slug, and opens the other ecosystem's at its address") |
| adh-sites-100 | member-view | the same list, no `onMoved` | only "Workspace run" in the rail and the list, opening `navigate(["narratives-run"])` ("without an onMoved shows a member one row per slug, the workspace's own") |
## Edge Cases

- A site titled with an empty string is shown by its slug everywhere a name is drawn.
- A site whose `templateKey` is null or unknown to the catalog reads "Custom".
- A path whose first segment is `archived` always opens the list, and one whose first segment is `new` always opens the wizard; sites with those slugs cannot be addressed, so the settings form refuses both as a slug before saving, the wizard refuses them, and the backend refuses them with `slug_reserved` too.
- The path grammar accepts `settings` and `layout` as slugs, since each is only ever read as a second segment. The backend still reserves `settings` (with `catalog` and `validate`): the wizard refuses it before Create, while the settings form lets it through and shows the backend's `slug_reserved` under the slug field.
- A member who follows a link to `["new"]` sees the list with no wizard; a link to `["new", <key>]` with a key the catalog does not know opens the wizard on Starting point.
- The wizard's taken slugs are the ones the feature has read; a slug taken by a site created elsewhere since is caught by the backend's `slug_taken`, which sends the wizard back to Name.
- The same slug can name two sites of one workspace when they live in different ecosystems, since a slug is unique only within its ecosystem; the member's list is read by the workspace's handle, which answers the workspace's own ecosystem first, so a member's site view reads the site by its own `address.ecosystem`. With an `onMoved`, the member's rail and list and the visitor list show both, and the one served elsewhere opens at its own address; without one, each shows one row for the slug, the workspace's own site, since a row can open only by its slug. The visitor page at `/<owner>/sites/<slug>` shows the site the backend answers there and redirects only when that site's address is elsewhere; when the owner's own site is hidden from the reader it is not available, never the other ecosystem's twin.
- `address` cannot be a site's slug: the wizard refuses it before Create, and the settings form lets it through and shows the backend's `slug_reserved`.
- An old address (the workspace's handle, or a handle the ecosystem gave up) still answers a site, with the address it has now; the visitor feature reports it through `onMoved`, and so does the member feature for a site of another ecosystem the workspace owns (**member-moved**), and a host that passes none just draws the site.
- A list row from a backend older than the ecosystem address carries no `address` (or a null one): the site is taken as served where it was asked for, nothing has moved, and the member view reads it by the workspace's handle.
- A named ecosystem's handle is not known until its address read lands, so the wizard and the empty state show `…` (and the wizard no address line) rather than the workspace's slug; the workspace's own ecosystem shows the workspace slug in the meantime. When that read fails the feature says so above the pane, and a site created meanwhile whose answer carries no address shows no "Site address" snippet on Done.
- A title made only of symbols or non-Latin letters gives the slug `site`; an accented letter is dropped, so "Café" gives `caf`.
- The site address in the wizard is read from the page's origin on the client, so a server render shows no host.
- A template whose page has no data binding gives `<key>` in "Set a value"; a page with no log stream has no "Append a log line".
- The arranger reports no refused edit: a refused chip is disabled with its reason, and a drag the rules refuse leaves the page as it was.
- A site whose document cannot be read opens the layout view with an empty page.
- A layout save never sends `templateKey`, so a template site keeps its template name after its page is changed.
- A file the browser offers that the card refuses (too big or the wrong type) never reaches the backend; a file the backend refuses keeps its row with the reason until dismissed.
- A `.md`, `.csv` or `.json` file the browser gives no type (Safari gives none for `.md`) or another one (`application/vnd.ms-excel` for a `.csv`) is accepted by its name and stored under the type its extension stands for, not `application/octet-stream`.
- Leaving the settings page while uploads run aborts them, and each aborted upload's pending file is deleted by the data client ([adhsdk.ingredient.data.services.adh-sites.manage-client](cookbook:8d7e497a-7d39-4cff-a094-11d3950ed43a), upload-cleanup).
- Files can be deleted on an inactive or archived site, though none can be added there.
- An archived row in the unfiltered manager list, or in a member's visitor list, is filtered out of the live list.
- A manager with no archived sites still sees the rail's "Archived (0)" row, but the list pane draws no Archived card.
- The feature-off check reads only the live list's error; a failure of the archived list or the scope is not treated as feature-off.
- A timer that is due or overdue reads `1 min`, never `0 min` or a negative time, until the sweep acts and a list read picks up the change (`useManagedSites`, `useOwnerSites` and `useManagedSite` in [adhsdk.ingredient.data.services.adh-sites.manage-client](cookbook:8d7e497a-7d39-4cff-a094-11d3950ed43a) refetch every 30 seconds and on every window focus).
- A time slightly in the future (clock skew) reads `0 s ago`.
- `stateChangedAt` or `deletesAt` null on an archived row shows `—`.
- The ecosystem's `archivedDeleteAfterDays` not yet loaded shows `…` in the Archived card and settings, "deleted later" in the Archive menu hint, and disables Change.
- A days draft that is empty, fractional, below 1 or above 365 keeps Save disabled; the form is not submitted.
- A span set outside the standard list (from the command line or the API) is offered in its sorted place, named in minutes, hours or days by `spanLabel`.
- Renaming the slug moves to the new slug's settings; a refetch of the old slug that fails keeps the form, because the form draws whenever data is present.
- Archiving from the settings Danger zone closes the confirm even when the call fails, and does not leave the page; the failure shows in the Danger zone. Archiving from the header menu navigates to the list only on success.
- A failed Activate from the Archived card when there are no live sites shows under the empty state, above the card.
- A background refetch of an open site that fails keeps the banner and the page on screen with the error inline; only a failed read with nothing cached replaces them with the error.
- A refetch that brings another manager's change while the settings form is open does not mark the form dirty or revert that change on Save, because the form diffs against its seed; Discard re-seeds from the newer site.
- A save the backend normalises (a trimmed title, say) leaves the form clean, because the form re-seeds from the saved site.
- Two writes that fail in turn: the site view shows only the most recently submitted failure.
- A data value that `JSON.stringify` cannot serialise (a cycle) or that stringifies to `undefined` shows as its string form.
- A site that is not active cannot have its data cleared, because the backend refuses data writes there.
- The settings pane rendered for a member shows only the explanation and makes no read.
- A visitor's list shows only active sites: an inactive or archived site the owner list returns (to a signed-in manager of another ecosystem, say) would open on "not available", so the list does not hint that it exists.
- A visitor at a manager path (`archived`, `new`, a site's `settings` or `layout`) sees "This site is not available", the same as for a private or missing site, so the page never says whether the site exists.
- A visitor's site bar names the site by its slug until the owner list loads, or when the list does not hold it (a site shared with the visitor but not public, read signed out).
- The owner's name falls back to `@<owner>` while the principal is loading, when no user or organization has that handle, and when the lookup fails; the avatar then shows the handle's first letter.
- Whether to offer Sign in is read on each render from the stored token, so a sign-in in another tab shows on the next render.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `workspaceSlug` | `string` | required | The workspace whose sites to show; also the visitor routes' owner handle for a member. It is a site's address prefix only for the workspace's own ecosystem, and only until the ecosystem's handle is read |
| `path` | `readonly string[]` | required | The segments below `/<workspace>/sites` |
| `navigate` | `(segments: string[]) => void` | required | Go to new segments below `/<workspace>/sites` |

`AdhSitesVisitorFeature` takes `owner` (the handle, required), `path` and `navigate` as above but below `/<owner>/sites`, `signInHref` (required, the host's sign-in link that returns to the page) and `onMoved` (optional, `(path: string) => void`, called with a site's current address path when the site asked for is served at another address now). Here `owner` is an ecosystem's site handle or a workspace's handle.

`NewSiteWizard` also takes `initialTemplateKey`, `takenSlugs`, `onClose` and `onCreated`; `SiteArranger` takes `document`, `onChange`, `sampleData` and `className`; `SiteLayoutPane` and `SiteFilesSection` take the site (by slug and as `AdhManagedSite`).

Fixed values in source: the clock period (30 seconds, `CLOCK_MS`); the standard spans (`SPAN_OPTIONS`: 60, 360, 1440, 4320, 10080, 43200 minutes); the span a timer starts at when turned on (1440 minutes, `SITE_DEFAULT_SPAN_MINUTES`); the wizard's starting lifespan (24-hour inactivity timer restarting on push, 24-hour archive timer) and visibility (Ecosystem); the Custom key (`custom`); the slug limit (64) and reserved slugs (`settings`, `catalog`, `validate`, `address`, `new`, `archived`); the file limit (25 MiB, `SITE_FILE_MAX_BYTES`) and accepted types (`SITE_FILE_ACCEPT`: `image/*,application/pdf,text/*,.md,.csv,.json`); the palette drag type (`application/x-adh-site-element`); the gallery thumbnail's layout width and scale (640px, 0.4); the Data key hint's quote limit (80 characters); the document limits, which are the catalog's rules from `@adh-sdk/site-renderer`; the theme key sent on a theme change (`SITE_THEME_KEY`, `fishlamp`); the archived-deletion bounds (1 to 365 days, from adhbackend `siteSettingsSchema`); the Archived row id (`@archived`). A host `@import`s `@adh-sdk/adh-sites/sources.css` once so Tailwind scans the package's classes.

## Deep Linking

| Platform | URL Pattern |
|----------|-------------|
| Web | `/<workspace>/sites` (the list) |
| Web | `/<workspace>/sites/archived` (the list with Archived unfolded) |
| Web | `/<workspace>/sites/new` (the new site wizard) |
| Web | `/<workspace>/sites/new/<template>` (the wizard with a template chosen, on Name) |
| Web | `/<workspace>/sites/<slug>` (a site) |
| Web | `/<workspace>/sites/<slug>/settings` (its settings) |
| Web | `/<workspace>/sites/<slug>/layout` (its layout) |

A site's public address is `/<ecosystem handle>/sites/<slug>`: the handle names the site's ecosystem, which is the workspace's own handle only for the workspace's own ecosystem. The `<workspace>` above is the workspace a member opens; a site's own address is the one the backend gives it (`address.path`). A visitor reaches the same paths under the owner's handle, an ecosystem's site handle or a workspace's handle: `/<owner>/sites` (the owner's list) and `/<owner>/sites/<slug>` (a site); a site asked for at an old address (the workspace's, or a handle the ecosystem gave up) is served with its current address, and `onMoved` hands that path to the host to replace the URL; every other path draws "This site is not available" for a visitor. The host decides which component to mount, `AdhSitesFeature` for a member and `AdhSitesVisitorFeature` otherwise.

The package owns the grammar below the prefix (`parseSitesPath`, `sitesPathOf`); the host owns the prefix and turns `navigate`'s segments into a URL.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| level.title | "Sites" | Rail level title |
| level.empty | "No sites yet" | Rail empty label and list empty state title |
| common.loading | "Loading…" | Loading states |
| common.managers-only | "Only people who manage this workspace's sites can create one" | Tooltip on a member's disabled create buttons |
| detail.scope-error | "Couldn't load this workspace's sites." | Scope failed |
| detail.no-ecosystem | "This workspace has no ecosystem yet." | Scope none |
| detail.feature-off | "Sites isn't turned on for this workspace yet." | Feature guard |
| detail.feature-off-ecosystem | "Sites isn't turned on for this ecosystem yet." | Feature guard, scoped to a named ecosystem |
| list.error | "Couldn't load the sites." | List read failed |
| visitor.empty | "Nothing to see here" / "<owner> has no public sites right now." | Visitor list with no active site |
| visitor.subtitle | "@<owner> · Sites" | Visitor list header |
| visitor.updated | "Updated <ago>" | Visitor site card |
| visitor.not-available | "This site is not available" | Visitor site gone, or a manager path |
| visitor.not-available-body | "It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with." | Visitor not available |
| visitor.sign-in | "Sign in" | Visitor not available, signed out |
| list.subtitle | "Small live pages that you or your models publish and feed with data." | List heading |
| archived.title | "Archived (<n>)" | Rail row and disclosure title |
| archived.delete-after | "Archived sites are deleted after <n> days" | Archived card foot, settings |
| delete.body | "Removes the page, its data, its logs and its files now. This cannot be undone." | Delete confirms |
| view.missing | "This site doesn't exist" | Missing site |
| banner.inactive | "This site is inactive. Data pushes are refused." | Inactive banner |
| banner.archived | "This site is archived." | Archived banner |
| settings.member | "Only people who manage this workspace can change a site's settings." | Member on settings |
| settings.slug-taken | "Another site already uses this slug. Choose another." | Slug refusal |
| settings.slug-reserved | "This slug is reserved. Choose another." | Slug refusal |
| data.clear-needs-active | "Activate the site to clear its data" | Clear tooltip on a site that is not active |
| wizard.steps | "Starting point", "Name", "Arrange", "Access and lifespan", "Done" | Wizard step track |
| wizard.create | "Create site" / "Creating…" | Wizard Create button |
| wizard.checking | "Checking…" | Wizard Next and layout Save while validating |
| wizard.faults | "The page can't be saved yet:" | Wizard Arrange faults |
| wizard.mcp | "Models can do the same through MCP: the hub's MCP server has the same set-data and append-log tools." | Wizard Done |
| slug.pattern | "Use lower-case letters, digits and hyphens." | Slug problem |
| slug.reserved | "That address is reserved." | Slug problem |
| slug.taken | "A site already uses that address." | Slug problem |
| arranger.empty-settings | "Select an element to edit its settings." | Arranger Settings column |
| arranger.drop | "Drag an element here, or click one in the palette to add it at the end" | Arranger drop zone |
| prop.remove | "Remove element" | Prop editor |
| layout.member | "Only people who manage this workspace can change a site's layout." | Member on layout |
| layout.faults | "The layout can't be saved yet:" | Layout faults |
| files.subtitle | "Images and documents the page can show or link to." | Files card |
| files.drop | "Drop files here, or choose files" | Files drop zone |
| files.needs-active | "Activate the site to add files" | Files drop zone on a site that is not active |
| files.empty | "No files yet." | Files card |
| files.delete-body | "Removes the file from the site. A page that shows or links to it shows nothing there." | File delete confirm |
| time.units | "s", "min", "h", "day"/"days", "ago", "no timer" | `site-time.ts` wording |

These keys describe intent, not an implemented lookup: every string is an English literal in the source, with no resource file or i18n call. Plurals are English-only (`n === 1` checks). Byte sizes use `formatBytes` from `@adh-sdk/ui`.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the feature adds no animation of its own; the disclosure, menus and dialogs are the shared components'. |
| Increase Contrast | Deferred to the theme and the `apt-*` tokens; see the open question on `token-contrast`. |
| Differentiate Without Color | The state badge and state control carry the state's word beside its colour; lifespan text carries its words with the tone; the rail's state dot is decorative and the sublabel repeats the state in words. |

## Feature Flags

Not applicable: the package reads no flag. Whether Sites is on for an ecosystem is the backend's feature guard, which the feature reads from the list error through `isSitesFeatureOff`.

## Analytics

Not applicable: the feature emits no events.

## Privacy

- **Data collected**: None. The feature collects no telemetry.
- **Storage**: Not applicable. It stores nothing; reads are held in the toolkit's react-query cache by `@adh-sdk/data/adh-sites`, keyed by tenant.
- **Transmission**: The feature itself makes no request; every read and write is a call of `@adh-sdk/data/adh-sites` against the backend's Sites routes, and a file's bytes go from the browser straight to storage through a presigned PUT. The Access setting decides who may open a site: ecosystem members, anyone signed in, or anyone. A file uploaded to a public site can be shown to anyone who opens it. The visitor view reads the owner list, the owner's public profile and the site's visitor routes as the visitor; signed out, they carry no credential, and it shows the same not-available state for a private, inactive or missing site, so it never says which.
- **Retention**: Not applicable. Deleting a site removes its page, data, logs and files at the backend, and deleting a file removes that file; archived sites are deleted after the ecosystem's configured days.

## Logging

Not applicable: the feature writes no log; failures are shown to the user in the pane where they happen.

## Platform Notes

- **SwiftUI**: Present the wizard as a `.sheet` holding a `NavigationStack` of steps, the gallery as a `LazyVGrid` of selectable tiles rendering each template with `ImageRenderer` at a fixed width, and the arranger as an `HStack` of three columns (a `VStack` below the regular size class) with an `OutlineGroup` or `List` with `.onMove` for the page, `.draggable` / `.dropDestination` for palette chips, and a `Form` for the prop editor. Upload files with `.fileImporter` and `.dropDestination(for: URL.self)`, showing a `ProgressView(value:)` per upload and cancelling its `Task`. Build the feature as a `NavigationSplitView` whose sidebar `List` is the Sites level (rows with a coloured `Circle` dot, an "Archived (N)" row) and whose detail switches on a `SitesView` enum decoded from the path. Draw the list with `Table` on macOS (columns per **list-columns**) or a `List` on iOS, row actions as `Button`s with `.help` and `.accessibilityLabel("Archive \(name)")`. The header controls are `Menu`s in `.toolbar`; the banner a tinted `GroupBox` or `Label` row; settings a `Form` with `Section`s, `Toggle`, `Picker(.menu)` for spans and `Picker(.radioGroup)` / `.inline` for theme and access. Drive the shared clock with `TimelineView(.periodic(from:by: 30))`. Confirm destructive acts with `.confirmationDialog`, and guard leaving a changed form with `interactiveDismissDisabled` plus an alert.
- **Compose**: Present the wizard as a full-screen `Dialog` (a `ModalBottomSheet` on a phone) with a `HorizontalPager` of steps, the gallery as a `LazyVerticalGrid` of `Modifier.selectable` tiles, and the arranger's page as a `LazyColumn` reordered with a drag modifier and `Modifier.dragAndDropSource` / `dragAndDropTarget` for chips. Pick files with `rememberLauncherForActivityResult(GetMultipleContents())`, with a `LinearProgressIndicator` per upload and a cancellable `Job`. Use a `NavigationSuiteScaffold` or `ListDetailPaneScaffold`: the list pane is the rail level, the detail pane switches on a sealed `SitesView`. Rows as `ListItem` with `IconButton`s carrying `contentDescription` naming the site; the table as a `LazyColumn` with a header row. Header controls are `DropdownMenu`s anchored to `AssistChip`s; the banner a `Card` with `containerColor` from the warning role; settings `OutlinedTextField`, `Switch`, `ExposedDropdownMenuBox` for spans and `RadioButton` rows with `Modifier.selectable` and `Role.RadioButton`. Tick `now` from a `LaunchedEffect` loop with `delay(30_000)`. Confirm with `AlertDialog`; guard leaving with `BackHandler(enabled = dirty)`.
- **React/Web**: Source is React 19 TypeScript at `packages/web/packages/features/adh-sites/src/`: `AdhSitesFeature.tsx` (entry, rail level), `AdhSitesVisitorFeature.tsx` (the visitor entry: owner header, list, site bar, not available; `usePublicPrincipal` from `@adh-sdk/adh/profile`), `sites-path.ts` (grammar and `RESERVED_SITE_SLUGS`, no React), `sites-scope.tsx` (scope hook, context, `useSitesNow` clock), `site-time.ts` (wording, `nextSweepStep` and `LIFESPAN_TONE_CLASS`, no React), `site-badges.tsx` (badges, `siteTemplateName` and `siteDisplayName`), `SitesListPane.tsx`, `ArchivedSitesCard.tsx`, `SiteViewPane.tsx`, `SiteHeaderControls.tsx`, `SiteStateBanner.tsx`, `SiteSettingsPane.tsx`, `site-settings-form.ts` (form rules, no React), `SiteDataSection.tsx`, `SiteAccessFields.tsx`, `SiteFilesSection.tsx`, `NewSiteWizard.tsx`, `SiteTemplateGallery.tsx`, `SiteArranger.tsx`, `SitePropEditor.tsx`, `SiteLayoutPane.tsx`, and the plain modules `site-slug.ts`, `site-document-edit.ts`, `site-prop-kind.ts`, `site-push-commands.ts` and `site-file-accept.ts` (`site-slug.ts` builds its reserved set on `RESERVED_SITE_SLUGS`). The arranger's drag and drop is `SortableSurface`, `SortableZone`, `SortableItem` and `DragGrip` from `@adh-sdk/ui/components/dnd`, with `ReorderControl` for the keyboard; palette chips use native HTML drag with their own data type. The wizard's address is read with `useSyncExternalStore` so the server renders none. It builds with `tsup` plus `tsc --emitDeclarationOnly`; the `development` export condition points at `src` for HMR. The rail integration uses `RailHostBoundary`, `StackLevels`, `ToolbarPortal` and `useRailExitGuard` from `@adh-sdk/resource`, and title hoisting `useDetailTitle` from `@adh-sdk/ui/blocks/detail-title`. A disabled button's tooltip sits on a wrapping `span` because disabled buttons get no pointer events. The settings form holds its seed site in state beside the form and diffs against it. `ArchivedSitesCard` follows its `open` prop by comparing against the last prop in state during render, not in an effect. Tests are Vitest with Testing Library and jsdom.
- **AppKit / UIKit**: On AppKit, an `NSSplitViewController` with a source-list `NSOutlineView` for the level and an `NSTableView` per table; row actions as borderless `NSButton`s with `toolTip` and `setAccessibilityLabel`; header controls as `NSPopUpButton`s in the window's `NSToolbar`; settings with `NSTextField`, `NSSwitch`, `NSPopUpButton` and radio `NSButton`s; confirms as `NSAlert` with `hasDestructiveAction`. On UIKit, a `UISplitViewController` with `UICollectionView` list layouts, `UIMenu` on `UIButton` for state and visibility, `UIContextualAction` swipe actions for row acts, and a `UIAlertController` for confirms. Tick the clock with a `Timer` every 30 seconds, invalidated when the view goes away. The wizard is a sheet window (`beginSheet`) or a `UINavigationController` presented modally; the arranger's page is an `NSOutlineView` with drag reordering through its data source's pasteboard writer, or a `UICollectionView` with `UICollectionViewDragDelegate` and `UICollectionViewDropDelegate`; files come in through `NSOpenPanel` or `UIDocumentPickerViewController` with an `NSProgressIndicator` or `UIProgressView` per upload.
- **WinUI 3**: Host the feature in a `NavigationView` (or a `SplitView`) whose pane `ListView` is the Sites level: each item a `Grid` with an `Ellipse` dot (`Fill` from `SystemFillColorSuccessBrush` / `SystemFillColorCautionBrush`), title and a secondary `TextBlock` sublabel, and a final "Archived (N)" item, set apart by giving the last site's `ListViewItem` a bottom `Border` (`BorderThickness="0,0,0,1"`). Map the path to a `Frame.Navigate` target per `SitesView` kind. Draw the list as a `ListView` with a `Grid` header (WinUI 3 has no `DataGrid`); row actions are `AppBarButton`s or `Button`s with `SymbolIcon`, `ToolTipService.ToolTip` and `AutomationProperties.Name="Archive {name}"`. The Archived card is an `Expander` (`IsExpanded` bound so it opens on the archived path and never closes from it). The header controls are `DropDownButton`s with `MenuFlyout` (`ToggleMenuFlyoutItem` for the current choice) placed in the page header; the banner is an `InfoBar` with `Severity="Warning"`, `IsClosable="False"` and an `ActionButton` for Activate. Settings is a two-column `Grid` (one column below the wide visual state, via `VisualStateManager` `AdaptiveTrigger MinWindowWidth`) of cards (`Border` with `CornerRadius="8"` and `CardBackgroundFillColorDefaultBrush`) holding `TextBox`, a `RadioButtons` control for theme and access, `ToggleSwitch` and `ComboBox` for spans; Save and Discard in a `CommandBar`. Confirm with `ContentDialog` (`DefaultButton="Close"`, primary button styled destructive). Drive the clock with a `DispatcherQueueTimer` at 30 seconds, and the JSON viewer with a read-only `TextBox` in `ScrollViewer`, never a `WebView2`. The wizard is a `ContentDialog` whose content switches per step (with `FullSizeDesired` on Arrange), the gallery a `GridView` with `SelectionMode="Single"`, and the arranger's page a `TreeView` with `CanDragItems` and `CanReorderItems`, with palette chips as `CanDrag` elements setting `DataPackage` text; files come in through `FileOpenPicker` or `AllowDrop` on the drop zone, with a `ProgressBar` per upload and a `CancellationTokenSource`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/features/adh-sites/src/` | confirmed (2.0.0) |

## Design Decisions

- **Decision**: The feature is one mounted component that takes the workspace slug, the path below `/<workspace>/sites` and a `navigate` callback, and owns the grammar below that prefix.
  **Rationale**: The host keeps routing and URL building; the package keeps every view decision. The grammar is plain functions so the host's server page reads the same rules.
  **Approved**: pending

- **Decision**: A site's address is built from the ecosystem's handle (`siteHandle`, or the site's own `address`), never from the workspace slug.
  **Rationale**: The first segment of `/<handle>/sites/<slug>` names the site's ecosystem, which is the workspace's own slug only for the workspace's own ecosystem; a named ecosystem has a handle of its own, and a slug is unique only within it. A pane that does not know the handle yet shows none (`…`) rather than a wrong one.
  **Approved**: pending

- **Decision**: The visitor feature reports a moved site through an optional `onMoved(path)` and never navigates itself.
  **Rationale**: A public site is redirected by the host's server before the page draws, but a site only a signed-in reader may see is known only after the owner list loads; the host owns the URL, as it owns the prefix, so the feature hands it the path and a host that does not redirect passes nothing.
  **Approved**: pending

- **Decision**: The role decides the routes: a manager reads the ecosystem's manager routes and sees every control; a member reads the visitor list for the workspace handle and sees none.
  **Rationale**: The backend's visitor list is what a member may see, and the manager routes are what a manager may change, so the client never shows a control the backend would refuse.
  **Approved**: pending

- **Decision**: The feature keeps one clock, reset every 30 seconds by the scope provider, and every relative time is computed from it.
  **Rationale**: Every time on the page moves together, none is computed from `Date.now()` during render, and `untilText` never reads below `1 min` because a seconds count would be stale before the next tick.
  **Approved**: pending

- **Decision**: Settings Save sends one PATCH with only the changed fields, built by plain functions outside React.
  **Rationale**: The backend refuses an empty body, a partial body never overwrites a field changed elsewhere, and the rules are tested without a render.
  **Approved**: pending

- **Decision**: A view's writes are owned by the pane and shared with its header controls and banner, and the pane shows the most recent failure under the header.
  **Rationale**: The header controls are portalled into the detail header, where they cannot draw an error; one place for failures means one message, the newest.
  **Approved**: pending

- **Decision**: The settings form diffs against the site it was seeded from, re-seeding after a save and on Discard.
  **Rationale**: The site read polls, so diffing against the latest read would turn someone else's change into a pending edit that Save would revert; re-seeding from the saved site leaves a backend-normalised value clean.
  **Approved**: pending

- **Decision**: The form refuses a reserved slug (`RESERVED_SITE_SLUGS` in `sites-path.ts`) before saving, though the backend refuses it too.
  **Rationale**: The grammar owns those first segments, so a site slugged `archived` could not be opened from these paths, and `new` opens the new site wizard. Checking in the client fails faster and keeps the list beside the grammar that needs it.
  **Approved**: pending

- **Decision**: A failed background refetch of an open site keeps the cached site on screen with the error inline.
  **Rationale**: The site polls every 30 seconds, so one transient failure would otherwise blank a page that is still accurate; the full error replaces the page only when nothing is cached.
  **Approved**: pending

- **Decision**: Template names, lifespan tone colours and the next sweep step each have one shared definition (`siteTemplateName`, `LIFESPAN_TONE_CLASS`, `nextSweepStep`).
  **Rationale**: The rail, the tables, the header and the settings card word and colour the same facts; one definition keeps them from drifting apart.
  **Approved**: pending

- **Decision**: The wizard is a route (`new`, `new/<template>`) drawn as a dialog over the list, and a member at that route sees only the list.
  **Rationale**: A template starter can link straight to Name, the browser's Back closes the wizard, and the list stays behind it; the backend refuses a member's create, so the client never offers it.
  **Approved**: pending

- **Decision**: Custom sites are arranged in the wizard and checked by the backend's validator before Create; template sites skip Arrange and send only their key.
  **Rationale**: The validator is the one judge of a page, so a fault shows on the step that made it rather than as a refused create; a template's page is already valid and stays linked to its key.
  **Approved**: pending

- **Decision**: The slug follows the title until it is edited by hand, and its rules (pattern, reserved slugs, the slug a title gives) mirror the backend's. The reserved set spreads the path grammar's `RESERVED_SITE_SLUGS` and adds only the route segments.
  **Rationale**: Most people never need to touch the slug, and a slug checked in the client as it is typed means the backend's refusal is the rare case of a site created elsewhere in the meantime. Building on the grammar's own list keeps the two from drifting: a segment the grammar claims is reserved in the wizard too.
  **Approved**: pending

- **Decision**: The arranger is one component, used by the wizard and by the layout view, over pure document edits that refuse in place of erroring.
  **Rationale**: One arranger means one set of rules for creating and changing a page; pure edits test without a render, and a refused edit returning the same document lets the component tell "nothing happened" by identity.
  **Approved**: pending

- **Decision**: A palette chip is disabled with its reason rather than failing when pressed, and adds into the selected container when that container accepts it.
  **Rationale**: The reader learns the page's limits before trying, and placing an element where the selection is matches how the page is being built.
  **Approved**: pending

- **Decision**: A layout save sends only `{ document }`, after the validator passes it.
  **Rationale**: Changing a page must not change anything else about the site, and leaving the template key keeps the site's template name; the validator is checked first so a refused save never leaves the reader guessing.
  **Approved**: pending

- **Decision**: The Done step shows the exact `adh` commands for the new site, built from its page alone, with placeholders where the values go.
  **Rationale**: The next thing a new site needs is data; a command that works when pasted, against the key the page actually reads, is the shortest path to a live page. A template's sample data is the gallery's demo content, not the reader's: putting it in the command pasted someone else's text, with escaped line breaks, into the new site.
  **Approved**: pending

- **Decision**: The wizard dialog keeps one size on every step and scrolls its body.
  **Rationale**: A dialog that resized per step moved its buttons under the pointer and wrapped its step track; one size, with the body scrolling, keeps every control where it was.
  **Approved**: pending

- **Decision**: The Files card checks size and type in the browser, uploads straight to storage, and names each backend refusal in a sentence.
  **Rationale**: A file that would be refused never costs an upload; presigned uploads keep the bytes off the API; and the reader is told what to do, not a code.
  **Approved**: pending

- **Decision**: Access and Lifespan are one pair of shared fields used by settings and the wizard.
  **Rationale**: The same choices read the same way in both places, and a fix to one is a fix to both.
  **Approved**: pending

- **Decision**: The Archived card follows the path only towards open: the archived path unfolds it, and leaving that path does not fold it.
  **Rationale**: A reader who unfolded the card by hand keeps it open, while the rail's Archived row still always shows it.
  **Approved**: pending

- **Decision**: Log streams have no Clear, and Clear on data is disabled on a site that is not active.
  **Rationale**: The backend has no route to clear a log stream and refuses data writes on a site that is not active, so the controls match what the backend allows.
  **Approved**: pending

- **Decision**: A visitor gets its own component, `AdhSitesVisitorFeature`, at the same paths, rather than a third role inside `AdhSitesFeature`.
  **Rationale**: The member feature rests on a workspace scope, a tenant and the rail stack, none of which a signed-out reader has. A separate entry needs none of them, shares the grammar, the badges, the clock and the data hooks, and has no management control to hide.
  **Approved**: pending

- **Decision**: The visitor view draws one not-available state for a private, inactive, archived or missing site and for every manager path, and lists only active sites.
  **Rationale**: Saying "private" or "inactive" would tell a stranger the site exists. Sign in is offered only when signed out, because a signed-in visitor is already the account it would have been shared with, or is not.
  **Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | best-practices |
| [adc.check.accessibility.screen-reader-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0720ed85-3747-546a-b2ed-6a909f44dd43) | passed | accessibility |
| [adc.check.accessibility.contrast-ratio](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a344a531-d87a-5c07-9e1d-747f8105bafa) | partial | accessibility |
| [adc.check.platform-compliance.deep-linking-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c2a477a7-bd42-5e3f-9ebd-5a64b4b63de4) | passed | platform-compliance |
| [adc.check.platform-compliance.platform-theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/d2b685fd-b481-5d38-bd70-403bd202b5c6) | passed | platform-compliance |
| [adc.check.security.server-side-authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/90e085e3-5112-5c02-9c10-4a2e324eeca1) | passed | security |
| [adc.check.reliability.graceful-degradation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9a57e6ff-2e53-5163-8cce-6783d44f6b9f) | passed | reliability |
| [adc.check.internationalization.no-hardcoded-strings](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c8f9f270-e8cb-57b9-a48f-296d6f260b3a) | failed | internationalization |

The feature separates its concerns: the path grammar, the time wording, the settings-form rules, the slug rules, the document edits, the prop kinds, the push commands and the file checks are plain modules with no React, the scope and clock live in one provider, and each pane is its own module over the shared data client. Vitest suites cover the grammar, the time wording, the form rules, the slug rules, the document edits, the prop kinds, the push commands, the file checks, the list, site view, settings and layout panes, the visitor view, the wizard, the arranger, the Files card and the new and layout routes; the rail level, the scope clock, the Data card's View dialog and the template gallery have no test of their own, so unit-test coverage is partial. Every failure has a visible place: scope and list errors in the detail panel, write errors beside the act or under the header, destructive-act errors inside their confirms, and the feature guard as its own state. Every icon button and table has an accessible name, menu triggers announce their value, and every drag in the arranger has a keyboard or click equivalent. The URL grammar makes every view linkable. Colours are the theme's `apt-*` tokens only. Authorization is the backend's: the feature shows controls, the wizard, the layout view and the Files card only to a manager, and the backend refuses any write it does not allow. Contrast is partial because the tinted state control and dim captions have not been measured, the open question on `token-contrast`. Strings are English literals with no externalization, so no-hardcoded-strings fails.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-02 | Mike Fullerton | Wizard keeps one size on every step and scrolls its body; step track reads Arrange; Done snippets wrap; push commands built from the new site alone (placeholders, Markdown heredoc), never template sample data |
| 1.4.0 | 2026-12-02 | Mike Fullerton | Add named-ecosystem-scope: a host may open Sites on one named ecosystem (a product's Sites row), as its manager; vector adh-sites-079 |
| 1.3.0 | 2026-12-01 | Mike Fullerton | Phase 10: the visitor view (AdhSitesVisitorFeature: owner header, active-site cards, slim site bar, one not-available state with Sign in when signed out), useSitesNow and the shared siteDisplayName (vectors 070-077) |
| 1.2.0 | 2026-12-01 | Mike Fullerton | Phase 9: the new site wizard and template gallery, the arranger and prop editor, document edits, slug rules (reserved set built on RESERVED_SITE_SLUGS), push commands, the layout view and Edit layout, the Files card, shared access fields, New site enabled for managers, and the new and layout path views |
| 1.1.1 | 2026-12-01 | Mike Fullerton | Point the review-fix vectors 028-033 at their tests |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Review fixes: reserved slugs refused in settings, seed-diffed form, refetch errors inline, empty-state write error, shared template, tone and sweep-step helpers |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial ingredient for the ADH Sites phase 8 feature |
