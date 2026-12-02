---
id: c476a083-02a4-44ae-ba3e-2544f7dfb3ee
title: "ADH Sites Feature"
type: ingredient
version: 1.1.1
status: review
language: en
created: 2026-12-01
modified: 2026-12-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The hub's Sites feature: rail level, path grammar, sites list, site view with its controls, and site settings."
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

`@adh-sdk/adh-sites` is the hub's Sites feature: the pages where a workspace sees and manages its ADH sites, the small live pages its people and models publish and feed with data. A host mounts one component, `AdhSitesFeature`, under `/<workspace>/sites`, and gives it the workspace slug, the path segments below that prefix and a `navigate` callback. The feature does the rest.

- **The scope.** `useSitesScope` resolves the workspace's infrastructure ecosystem through `useWorkspaceDefaultEcosystemId`. The sites live in that ecosystem. A caller who manages it (`canManage`) reads the manager routes and sees every control; a plain member reads the visitor list for the workspace's handle and sees no controls.
- **The rail level.** The feature publishes one "Sites" level into the hub's rail stack (`StackLevels`), with a row per live site, an "Archived (N)" row for a manager, and a disabled "New site" tool. With no rail host above it, `RailHostBoundary` draws the stack itself.
- **The path grammar.** `parseSitesPath` and `sitesPathOf` turn the segments below `/<workspace>/sites` into one of three views, and back: the list (optionally with Archived unfolded), a site, or a site's settings. They are plain functions so a host's server page can read the same grammar.
- **The list.** `SitesListPane` draws the heading and counts, a table of the active and inactive sites with their row actions, an empty state when there are none, and, for a manager, the `ArchivedSitesCard` under it.
- **The site view.** `SiteViewPane` draws one site through `LiveSite` from `@adh-sdk/site-renderer/live`. For a manager it hoists the title and `SiteHeaderControls` (state, visibility, lifespan with Extend, settings gear) into the detail header and shows `SiteStateBanner` over an inactive or archived site.
- **The settings.** `SiteSettingsPane` is a manager-only form (General, Access, Lifespan) with the `SiteDataSection` card and a Danger zone beside it. Save sends one PATCH carrying only the changed fields, built by the plain functions in `site-settings-form.ts`.

All reads and writes go through `@adh-sdk/data/adh-sites` (`useManagedSites`, `useManagedSite`, `useOwnerSites`, `useSitesSettings`, `useAdhSiteMutations`, `fetchSiteData`, `fetchSiteLogStreams`, `isSitesFeatureOff`); the feature makes no request of its own. Relative times come from `site-time.ts`, read against one clock the scope provider ticks every 30 seconds. The package's public exports are `AdhSitesFeature` and its props type, the path grammar (`parseSitesPath`, `sitesPathOf`, `SitesView`) and the time wording (`agoText`, `untilText`, `lifespanText`, `spanLabel` and their types).

Creating a site is not part of this package yet: every "New site" and template-starter button is drawn disabled with the tooltip "Coming in the next release". The Files card of the settings page is not drawn.

## Behavioral Requirements

### The feature and its props

- **feature-props**: `AdhSitesFeature` MUST take `workspaceSlug` (the workspace whose sites to show, also the visitor routes' owner handle), `path` (the segments below `/<workspace>/sites`) and `navigate(segments)` (go to new segments below that prefix).
- **rail-host-boundary**: `AdhSitesFeature` MUST render its body inside `RailHostBoundary`, so the level merges into a host's rail stack when there is one and the feature draws its own stack when there is not.
- **resolve-scope**: The feature MUST resolve its scope with `useSitesScope(workspaceSlug)`: status `loading` while the ecosystem lookup is pending, `error` when it failed to load, `ready` when it gave an ecosystem id, and `none` otherwise; `canManage` MUST be true only when the status is `ready` and the lookup says the caller manages the ecosystem; `owner` MUST be the workspace slug.
- **manager-reads**: For a manager the feature MUST read the ecosystem's live sites with `useManagedSites(ecosystemId)` and its archived sites with `useManagedSites(ecosystemId, "archived")`, and MUST NOT read the visitor list.
- **member-reads**: For a member (scope ready, not a manager) the feature MUST read the visitor list with `useOwnerSites(owner)` and MUST NOT read the manager routes; the member's archived list MUST be empty.
- **filter-archived-from-live**: The live list MUST exclude every site whose state is `archived`, whichever list it came from.
- **detail-loading**: While the scope is loading, the detail panel MUST show the empty state "Loading…".
- **detail-scope-error**: When the scope failed to load, the detail panel MUST show "Couldn't load this workspace's sites." with "Reload the page to try again.".
- **detail-no-ecosystem**: When the scope is `none` or has no ecosystem id, the detail panel MUST show "This workspace has no ecosystem yet." with "Sites live in the workspace's ecosystem, so there is nowhere to keep one.".
- **detail-feature-off**: When the list's error satisfies `isSitesFeatureOff` (404 `feature_not_enabled` or 403 `feature_removed`), the detail panel MUST show "Sites isn't turned on for this workspace yet." and the rail level MUST list no rows.
- **detail-route-view**: Once the scope is ready and the feature is on, the detail panel MUST draw the pane the path names inside `SitesScopeProvider`: `SiteViewPane` for a site view and `SiteSettingsPane` for a settings view, each keyed by the slug, and for the list view "Loading…" while the list is pending, "Couldn't load the sites." with the error's message when it failed, and `SitesListPane` otherwise.
- **scope-context**: `SitesScopeProvider` MUST hand every pane the ecosystem id, `canManage`, the owner handle, the workspace slug, a `navigate(view)` that calls the host's `navigate` with `sitesPathOf(view)`, and `now`.
- **one-clock**: `SitesScopeProvider` MUST hold one `now` (epoch ms), set when it mounts and reset to the current time every 30 seconds, and clear its interval when it unmounts. Every relative time in the feature MUST be computed from this `now`.
- **context-outside-feature**: `useSitesContext` MUST throw "useSitesContext: a Sites pane rendered outside AdhSitesFeature" when no provider is above it.

### The rail level

- **level-identity**: The level MUST have id `adh-sites`, title "Sites", item noun "site" and no overview row.
- **level-rows**: Each live site MUST be a row whose id is the slug, whose label is the title (or the slug when the title is empty), whose sublabel is `<template name> · <state>`, and whose icon is a state dot: green for `active`, orange for `inactive`, dim otherwise.
- **template-name**: A template name MUST be the catalog name of the site's `templateKey` from `siteTemplates`, or "Custom" when the key is null or not in the catalog, read through the one shared `siteTemplateName` (`site-badges.tsx`) by the rail, the tables and the starters alike.
- **archived-row**: For a manager the level MUST end with a row of id `@archived`, labelled `Archived (<count>)` with an archive icon, drawn even when the count is zero, and the last site row MUST carry a divider after it; with no live sites the Archived row is the only row and no divider is drawn. A member's level MUST have no Archived row.
- **level-rows-gated**: The level MUST list no rows until the scope is ready, and none when the feature is off.
- **level-selection**: The selected row MUST be the slug for a site or settings view, `@archived` for the list view with Archived open when the caller is a manager, and none otherwise.
- **level-select**: Choosing the `@archived` row MUST navigate to `["archived"]`; choosing a site row MUST navigate to `[<slug>]`; clearing the selection MUST navigate to `[]`.
- **level-empty-label**: The level's empty label MUST be "Loading…" while the list is pending and the scope is ready, and "No sites yet" otherwise.
- **level-busy**: The level MUST show busy while the scope is loading or either list query is fetching.
- **new-site-tool**: The level's title action MUST be a disabled ghost icon button with the accessible name "New site (Coming in the next release)", wrapped in an element whose title is "Coming in the next release" so the tooltip shows on the disabled button.

### The path grammar

- **parse-list**: `parseSitesPath` MUST return `{ kind: "list" }` when no non-empty segment remains.
- **parse-archived**: `parseSitesPath` MUST return `{ kind: "list", archived: true }` when the first segment is `archived`, whatever follows it; no site is addressable by the slug `archived`.
- **parse-settings**: `parseSitesPath` MUST return `{ kind: "settings", slug }` when the second segment is `settings`.
- **parse-site**: `parseSitesPath` MUST return `{ kind: "site", slug }` for any other first segment, ignoring a second segment other than `settings`.
- **parse-drop-empty**: `parseSitesPath` MUST drop empty segments before reading, and MUST ignore everything past the second segment.
- **reserved-slugs**: `sites-path.ts` MUST export `RESERVED_SITE_SLUGS` (`archived` and `new`, the first segments the grammar keeps for itself) and `isReservedSiteSlug(slug)`, true only for those. `settings` is only ever a second segment, so it is not reserved. The backend reserves the same slugs (`422 slug_reserved`, adhbackend `RESERVED_SITE_SLUGS` in `lib/sites/model.ts`).
- **path-of**: `sitesPathOf` MUST return `[]` for the list (and for the list with `archived: false`), `["archived"]` for the list with `archived: true`, `[slug]` for a site and `[slug, "settings"]` for settings, so `parseSitesPath(sitesPathOf(view))` equals `view`.

### Time wording

- **duration-unit**: A duration MUST read in its largest whole unit, rounded down: `<n> s` under a minute, `<n> min` under an hour, `<n> h` under a day, and `<n> day` or `<n> days` from a day up. A negative duration MUST read as zero.
- **until-floor**: `untilText(iso, now)` MUST never read below `1 min`: a time within the coming minute, or already past, reads `1 min`.
- **ago-text**: `agoText(iso, now)` MUST read `<duration> ago`, a time slightly in the future MUST read `0 s ago`, and `null` MUST read `—`.
- **next-sweep-step**: `nextSweepStep(site)` MUST read the site's `schedule` in the order `deletesAt`, `archivesAt`, `inactivatesAt` and return the first set as `{ act: "delete" | "archive" | "inactivate", at }`, or `null` when none is set. Every place that words the next sweep action (the lifespan line and the Lifespan card) MUST branch on it.
- **lifespan-text**: `lifespanText(site, now)` MUST word `nextSweepStep(site)`, giving `deletes in <until>` (tone `danger`), `archived in <until>` (tone `warn`) or `inactive in <until>` (tone `muted`), and `no timer` (tone `dim`) when it is `null`.
- **span-label**: `spanLabel(minutes)` MUST name a span in days when it is more than one day and a whole number of days, in hours when it is a whole number of hours (so one day is `24 hours`), and in minutes otherwise, pluralising the unit unless the count is one; with `singular: true` it MUST never pluralise.
- **tone-colours**: Wherever a lifespan is drawn, the colour MUST come from the shared `LIFESPAN_TONE_CLASS` in `site-time.ts`: tone `muted` MUST use `text-apt-text-muted`, `warn` `text-apt-orange`, `danger` `text-apt-red` and `dim` `text-apt-text-dim`.

### The list

- **list-heading**: With at least one live site, `SitesListPane` MUST show the heading "Sites", the line "Small live pages that you or your models publish and feed with data." followed by `<n> site(s) · <a> active · <i> inactive`, and a disabled "New site" button with the coming-soon tooltip.
- **list-columns**: The table (accessible name "Sites") MUST show Site (title or slug, with `/<slug>` beneath in mono), Template, State (state badge) and Visibility (visibility chip); for a manager it MUST add Lifespan (clock icon and `lifespanText` in its tone) and Last activity (`agoText` of `lastActivityAt`). A member's table MUST have neither of those columns, because visitor rows carry no `schedule` or activity time.
- **row-actions-member**: A member's row MUST offer only Open.
- **row-actions-manager**: A manager's row MUST offer Open, then Activate (green) for an inactive site or Deactivate otherwise, then Archive and Settings.
- **row-action-labels**: Each row action MUST be a ghost icon button whose title is the act and whose accessible name is `<act> <site name>`.
- **row-action-effects**: Open MUST navigate to the site, Settings to its settings, Activate to `setState(active)`, Deactivate to `setState(inactive)` and Archive to `setState(archived)`; the list MUST NOT ask before archiving.
- **row-busy**: While a `setState` call is pending, that site's Activate, Deactivate and Archive MUST be disabled; other rows MUST stay enabled.
- **list-error**: A failed `setState` (from a row action or the Archived card's Activate) MUST show its message in the pane's one write-error line: above the table when there are live sites, and under the empty state, above the Archived card, when there are none.
- **list-empty**: With no live sites, the pane MUST show the empty state "No sites yet" with an explanation naming the address `agenticdeveloperhub.com/<owner>/sites/<name>` and the `adh` command line, a disabled "New site" button, the line "Or start from a template", and disabled starter buttons for the Progress, Checklist, Run monitor and Status page templates, each named from the catalog.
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
- **member-view**: The member view MUST name the site from the visitor list (the same query the rail reads), show no controls and no banner, and draw `LiveSite` with the target `{ kind: "visitor", owner, slug }`.

### The header controls

- **state-control**: `SiteHeaderControls` MUST show the site's state as an outline button labelled Active, Inactive or Archived (accessible name `State: <label>`), toned green for active, orange for inactive and muted for archived, with a dot before the label except when inactive, opening a menu of Active ("accepts data"), Inactive ("refuses data pushes"), a separator, and Archive in red with the hint `deleted after <N day(s)>` (or "deleted later" until the settings load). The current state's row MUST show a check in place of its icon.
- **state-choose**: Choosing the current state MUST do nothing; choosing another MUST call `setState`, and choosing Archive MUST navigate to the list once the call succeeds.
- **visibility-control**: The visibility chip MUST be a menu trigger (accessible name `Visibility: <label>`) offering Ecosystem ("ecosystem members"), Hub ("anyone signed in") and Public ("anyone"), with a check on the current one. Choosing the current one MUST do nothing; choosing another MUST call `update` with `{ visibility }`.
- **lifespan-display**: The controls MUST show a clock icon and the site's `lifespanText`, in its tone, without wrapping.
- **extend-control**: Only on an active site, the controls MUST show an outline Extend menu offering "Restart the <span, singular> timer" (or "Restart the timer" when the inactivity timer is off), which calls `extend`, and, only when the inactivity timer is on, "Never go inactive", which calls `update` with `{ lifespan: { inactiveAfterMinutes: null } }`.
- **controls-busy**: While any of `setState`, `update` or `extend` is pending, the state, visibility and Extend triggers MUST be disabled.
- **settings-gear**: The controls MUST end with a ghost icon button titled and named "Site settings" that navigates to the site's settings, set between vertical separators.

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
- **general-card**: The General card MUST hold Title (input), Slug (input prefixed by `agenticdeveloperhub.com/<owner>/sites/`, with the hint "Changing the slug changes the address. The old one stops working."), Description (two-row textarea) and Theme (radio group of "FishLamp · dark", "FishLamp · light" and "Follow the visitor").
- **access-card**: The Access card MUST be a radio group of Ecosystem ("Only members of this ecosystem can open it."), Hub ("Anyone signed in to the hub can open it.") and Public ("Anyone on the internet can open it. No sign-in.").
- **lifespan-card**: The Lifespan card's description MUST be "When the site goes inactive and is archived." followed by the next sweep action from `nextSweepStep` ("It will be deleted in …", "It will be archived in …", "It now goes inactive in …" or "No timer is running."). It MUST hold a switch and span select for "Make inactive after", a switch for "Restart the timer whenever data is pushed" that is disabled while the inactivity timer is off, a switch and span select for "Archive after … inactive", and the line "Archived sites are deleted after <N day(s)>.". A span select MUST be disabled while its switch is off.
- **span-options**: A span select MUST offer 1 hour, 6 hours, 24 hours, 3 days, 7 days and 30 days, plus the site's saved span in order when it is none of those, plus the form's value when it is still missing, each named by `spanLabel`.
- **danger-zone**: The Danger zone MUST offer "Archive this site" (disabled when the site is already archived or a `setState` call is pending) and "Delete this site". Archive MUST confirm with "It stops serving and refuses data. You can activate it again for <N day(s)>." and close the confirm when the call settles, success or failure; a failure MUST show in the Danger zone. Delete MUST confirm with "Removes the page, its data, its logs and its files now. This cannot be undone.", show a failure in the confirm, and on success close the confirm and navigate to the list.

### The Data card

- **data-reads**: `SiteDataSection` MUST read the site's data documents and log streams through the manager target with `fetchSiteData` and `fetchSiteLogStreams`, cached under the site's own query key (`adhSitesKeys.site(...)` plus `"data"` or `"logs"`), so every Sites write, which invalidates every Sites read, refreshes them, and a delete or slug rename, which removes the old slug's site key, drops them by prefix.
- **data-summary**: The card MUST be headed "Data" with "What has been pushed to this site." followed by the total size of the documents (`formatBytes`) when there is at least one.
- **data-table**: The data table (accessible name "Data") MUST show Data key (mono), Type (the document's format), Size (`formatBytes`) and Last updated (`agoText`), with View and Clear actions named `View <key>` and `Clear <key>`.
- **data-states**: Each table MUST show "Loading…" while its read is pending, its error's message when the read fails, "No data pushed yet." or "No log streams yet." when it succeeded empty, and the table otherwise.
- **data-view**: View MUST open a dialog titled with the key that shows the value as pretty-printed JSON text in a `pre`, never as HTML; a value that cannot be serialised MUST show as its string form.
- **data-clear**: Clear MUST be disabled on a site that is not active, with the tooltip "Activate the site to clear its data"; on an active site it MUST open a destructive confirm titled `Clear <key>?` saying "Removes this data key from the site. The page shows it as empty until data is pushed again.", call `clearData` on confirm, close on success, show a failure in the confirm, and clear the error on Cancel.
- **log-table**: The log streams table (accessible name "Log streams") MUST show Stream (mono), Lines (`<lastSeq> line(s)`) and Updated (`agoText`), and MUST offer no Clear, since the backend has no route for it.

## Appearance

- **Corner radius**: Settings and Data cards `rounded-xl`; theme choices `rounded-lg`; code spans `rounded`; the visibility trigger `rounded-full`.
- **Padding**: Every pane `p-6`; settings and Data cards `p-4`; theme choices `p-2.5`.
- **Font**: Pane headings `text-lg font-semibold`; card headings `text-sm font-semibold`; table and card captions `text-xs`; slugs, data keys and stream names in the mono face.
- **Background**: Cards `bg-apt-bg`; code spans and the JSON viewer `bg-apt-surface-2`; the state control's face `bg-apt-green/15` when active and `bg-apt-orange/15` when inactive.
- **Foreground/Text**: Primary text `text-apt-text`, secondary `text-apt-text-muted`, tertiary `text-apt-text-dim`; lifespan tones as in **tone-colours**; the Deletes column, Archive menu row and Danger zone heading `text-apt-red`; Activate row actions `text-apt-green`.
- **Border**: Cards `border-apt-border`; the Danger zone `border-apt-red/40`; the Archived card's foot `border-t border-apt-border`; the chosen theme option `border-apt-gold`; the slug field `border-apt-red` while it carries a slug error.
- **Shadow**: None of its own; dialogs and menus use the `@adh-sdk/ui` components' own.
- **Min/Max size**: The Site column `minmax(10rem, 2fr)`; the data key and stream columns `minmax(7rem, 2fr)`; the span select `w-32`; the days input `w-20`; the JSON viewer `max-h-[60vh]`; the settings grid is two columns from the `lg` breakpoint and one below it.

All colours are the family's `apt-*` tokens; the feature sets no raw colour. Badges, buttons, menus, dialogs, tables, the disclosure, switches, radio groups, inputs, selects and the callout are the `@adh-sdk/ui` components.

## States

| State | Appearance change |
|-------|------------------|
| Default | The list, site view or settings the path names |
| Pressed | Delegated to the `@adh-sdk/ui` buttons and menu items |
| Disabled | "New site" and the template starters always disabled with the coming-soon tooltip; row actions while that site's `setState` is pending; header triggers while any write is pending; Clear on a site that is not active; Save and Discard while the form is unchanged or saving, and Save while the slug is reserved |
| Focused | Delegated to the `@adh-sdk/ui` components; the visibility trigger draws `focus-visible:ring-2 ring-apt-gold/40` |
| Loading | "Loading…" in the detail panel, the rail's empty label, the settings pane and the Data card's tables; the rail level shows busy while fetching |
| Empty | "No sites yet" with the starters; "No data pushed yet." and "No log streams yet." in the Data card; the Archived card draws nothing |
| Error | The scope and list error states; write errors above the list table (under the empty state when there are no live sites), a failed refetch inline over a still-drawn site, under the site header, above the settings form, in the Danger zone and inside confirms |
| Missing | "This site doesn't exist" with Back to Sites |
| Inactive / Archived site | The warning banner with Activate over the site; Extend hidden; Clear disabled |

## Accessibility

- Tables carry accessible names: "Sites", "Archived sites", "Data", "Log streams".
- Every icon-only button has an accessible name that names the site or key it acts on (`Open <site>`, `Archive <site>`, `View <key>`, `Clear <key>`, "Site settings"); every decorative icon is `aria-hidden`.
- Disabled buttons whose reason matters carry their tooltip on a wrapping element, because a disabled button receives no pointer events.
- Menu triggers announce the current value: `State: <label>`, `Visibility: <label>`.
- Settings fields are labelled: inputs through `Label htmlFor`, the radio groups by `aria-label` ("Theme", "Access"), each switch and span select by its own `aria-label`; the slug field sets `aria-invalid` when refused and `aria-describedby` to its hint.
- Destructive acts go through `AlertModal` confirms; leaving a changed form goes through `UnsavedChangesAlert`.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. Whether `text-apt-green` on `bg-apt-green/15` and `text-apt-orange` on `bg-apt-orange/15` (the state control), and the `text-apt-text-dim` captions, meet WCAG AA contrast in both themes cannot be read from the source; a measurement of the resolved token values in the light and dark themes would settle it.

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

## Edge Cases

- A site titled with an empty string is shown by its slug everywhere a name is drawn.
- A site whose `templateKey` is null or unknown to the catalog reads "Custom".
- A path whose first segment is `archived` always opens the list; a site with that slug cannot be addressed, so the settings form refuses `archived` (and `new`) as a slug before saving, and the backend refuses them with `slug_reserved` too.
- `settings` is accepted as a slug: it is only ever read as a second segment.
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

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `workspaceSlug` | `string` | required | The workspace whose sites to show; also the visitor routes' owner handle and the address prefix |
| `path` | `readonly string[]` | required | The segments below `/<workspace>/sites` |
| `navigate` | `(segments: string[]) => void` | required | Go to new segments below `/<workspace>/sites` |

Fixed values in source: the clock period (30 seconds, `CLOCK_MS`); the standard spans (`SPAN_OPTIONS`: 60, 360, 1440, 4320, 10080, 43200 minutes); the span a timer starts at when turned on (1440 minutes); the theme key sent on a theme change (`SITE_THEME_KEY`, `fishlamp`); the archived-deletion bounds (1 to 365 days, from adhbackend `siteSettingsSchema`); the Archived row id (`@archived`). A host `@import`s `@adh-sdk/adh-sites/sources.css` once so Tailwind scans the package's classes.

## Deep Linking

| Platform | URL Pattern |
|----------|-------------|
| Web | `/<workspace>/sites` (the list) |
| Web | `/<workspace>/sites/archived` (the list with Archived unfolded) |
| Web | `/<workspace>/sites/<slug>` (a site) |
| Web | `/<workspace>/sites/<slug>/settings` (its settings) |

The package owns the grammar below the prefix (`parseSitesPath`, `sitesPathOf`); the host owns the prefix and turns `navigate`'s segments into a URL.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| level.title | "Sites" | Rail level title |
| level.empty | "No sites yet" | Rail empty label and list empty state title |
| common.loading | "Loading…" | Loading states |
| common.coming-soon | "Coming in the next release" | Tooltip on the disabled create buttons |
| detail.scope-error | "Couldn't load this workspace's sites." | Scope failed |
| detail.no-ecosystem | "This workspace has no ecosystem yet." | Scope none |
| detail.feature-off | "Sites isn't turned on for this workspace yet." | Feature guard |
| list.error | "Couldn't load the sites." | List read failed |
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
- **Transmission**: The feature itself makes no request; every read and write is a call of `@adh-sdk/data/adh-sites` against the backend's Sites routes. The Access setting decides who may open a site: ecosystem members, anyone signed in, or anyone.
- **Retention**: Not applicable. Deleting a site removes its page, data, logs and files at the backend; archived sites are deleted after the ecosystem's configured days.

## Logging

Not applicable: the feature writes no log; failures are shown to the user in the pane where they happen.

## Platform Notes

- **SwiftUI**: Build the feature as a `NavigationSplitView` whose sidebar `List` is the Sites level (rows with a coloured `Circle` dot, an "Archived (N)" row) and whose detail switches on a `SitesView` enum decoded from the path. Draw the list with `Table` on macOS (columns per **list-columns**) or a `List` on iOS, row actions as `Button`s with `.help` and `.accessibilityLabel("Archive \(name)")`. The header controls are `Menu`s in `.toolbar`; the banner a tinted `GroupBox` or `Label` row; settings a `Form` with `Section`s, `Toggle`, `Picker(.menu)` for spans and `Picker(.radioGroup)` / `.inline` for theme and access. Drive the shared clock with `TimelineView(.periodic(from:by: 30))`. Confirm destructive acts with `.confirmationDialog`, and guard leaving a changed form with `interactiveDismissDisabled` plus an alert.
- **Compose**: Use a `NavigationSuiteScaffold` or `ListDetailPaneScaffold`: the list pane is the rail level, the detail pane switches on a sealed `SitesView`. Rows as `ListItem` with `IconButton`s carrying `contentDescription` naming the site; the table as a `LazyColumn` with a header row. Header controls are `DropdownMenu`s anchored to `AssistChip`s; the banner a `Card` with `containerColor` from the warning role; settings `OutlinedTextField`, `Switch`, `ExposedDropdownMenuBox` for spans and `RadioButton` rows with `Modifier.selectable` and `Role.RadioButton`. Tick `now` from a `LaunchedEffect` loop with `delay(30_000)`. Confirm with `AlertDialog`; guard leaving with `BackHandler(enabled = dirty)`.
- **React/Web**: Source is React 19 TypeScript at `packages/web/packages/features/adh-sites/src/`: `AdhSitesFeature.tsx` (entry, rail level), `sites-path.ts` (grammar and `RESERVED_SITE_SLUGS`, no React), `sites-scope.tsx` (scope hook, context, clock), `site-time.ts` (wording, `nextSweepStep` and `LIFESPAN_TONE_CLASS`, no React), `site-badges.tsx` (badges and `siteTemplateName`), `SitesListPane.tsx`, `ArchivedSitesCard.tsx`, `SiteViewPane.tsx`, `SiteHeaderControls.tsx`, `SiteStateBanner.tsx`, `SiteSettingsPane.tsx`, `site-settings-form.ts` (form rules, no React) and `SiteDataSection.tsx`. It builds with `tsup` plus `tsc --emitDeclarationOnly`; the `development` export condition points at `src` for HMR. The rail integration uses `RailHostBoundary`, `StackLevels`, `ToolbarPortal` and `useRailExitGuard` from `@adh-sdk/resource`, and title hoisting `useDetailTitle` from `@adh-sdk/ui/blocks/detail-title`. A disabled button's tooltip sits on a wrapping `span` because disabled buttons get no pointer events. The settings form holds its seed site in state beside the form and diffs against it. `ArchivedSitesCard` follows its `open` prop by comparing against the last prop in state during render, not in an effect. Tests are Vitest with Testing Library and jsdom.
- **AppKit / UIKit**: On AppKit, an `NSSplitViewController` with a source-list `NSOutlineView` for the level and an `NSTableView` per table; row actions as borderless `NSButton`s with `toolTip` and `setAccessibilityLabel`; header controls as `NSPopUpButton`s in the window's `NSToolbar`; settings with `NSTextField`, `NSSwitch`, `NSPopUpButton` and radio `NSButton`s; confirms as `NSAlert` with `hasDestructiveAction`. On UIKit, a `UISplitViewController` with `UICollectionView` list layouts, `UIMenu` on `UIButton` for state and visibility, `UIContextualAction` swipe actions for row acts, and a `UIAlertController` for confirms. Tick the clock with a `Timer` every 30 seconds, invalidated when the view goes away.
- **WinUI 3**: Host the feature in a `NavigationView` (or a `SplitView`) whose pane `ListView` is the Sites level: each item a `Grid` with an `Ellipse` dot (`Fill` from `SystemFillColorSuccessBrush` / `SystemFillColorCautionBrush`), title and a secondary `TextBlock` sublabel, and a final "Archived (N)" item, set apart by giving the last site's `ListViewItem` a bottom `Border` (`BorderThickness="0,0,0,1"`). Map the path to a `Frame.Navigate` target per `SitesView` kind. Draw the list as a `ListView` with a `Grid` header (WinUI 3 has no `DataGrid`); row actions are `AppBarButton`s or `Button`s with `SymbolIcon`, `ToolTipService.ToolTip` and `AutomationProperties.Name="Archive {name}"`. The Archived card is an `Expander` (`IsExpanded` bound so it opens on the archived path and never closes from it). The header controls are `DropDownButton`s with `MenuFlyout` (`ToggleMenuFlyoutItem` for the current choice) placed in the page header; the banner is an `InfoBar` with `Severity="Warning"`, `IsClosable="False"` and an `ActionButton` for Activate. Settings is a two-column `Grid` (one column below the wide visual state, via `VisualStateManager` `AdaptiveTrigger MinWindowWidth`) of cards (`Border` with `CornerRadius="8"` and `CardBackgroundFillColorDefaultBrush`) holding `TextBox`, a `RadioButtons` control for theme and access, `ToggleSwitch` and `ComboBox` for spans; Save and Discard in a `CommandBar`. Confirm with `ContentDialog` (`DefaultButton="Close"`, primary button styled destructive). Drive the clock with a `DispatcherQueueTimer` at 30 seconds, and the JSON viewer with a read-only `TextBox` in `ScrollViewer`, never a `WebView2`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/features/adh-sites/src/` | unverified |

## Design Decisions

- **Decision**: The feature is one mounted component that takes the workspace slug, the path below `/<workspace>/sites` and a `navigate` callback, and owns the grammar below that prefix.
  **Rationale**: The host keeps routing and URL building; the package keeps every view decision. The grammar is plain functions so the host's server page reads the same rules.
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
  **Rationale**: The grammar owns those first segments, so a site slugged `archived` could not be opened from these paths, and `new` is held for the New-site wizard's route in the next phase (the backend already reserves it). Checking in the client fails faster and keeps the list beside the grammar that needs it.
  **Approved**: pending

- **Decision**: A failed background refetch of an open site keeps the cached site on screen with the error inline.
  **Rationale**: The site polls every 30 seconds, so one transient failure would otherwise blank a page that is still accurate; the full error replaces the page only when nothing is cached.
  **Approved**: pending

- **Decision**: Template names, lifespan tone colours and the next sweep step each have one shared definition (`siteTemplateName`, `LIFESPAN_TONE_CLASS`, `nextSweepStep`).
  **Rationale**: The rail, the tables, the header and the settings card word and colour the same facts; one definition keeps them from drifting apart.
  **Approved**: pending

- **Decision**: Creating a site is drawn but disabled, with the tooltip "Coming in the next release".
  **Rationale**: The create wizard belongs to the next phase; the disabled buttons keep the layout of the mockups and tell the reader where creation will be.
  **Approved**: pending

- **Decision**: The Archived card follows the path only towards open: the archived path unfolds it, and leaving that path does not fold it.
  **Rationale**: A reader who unfolded the card by hand keeps it open, while the rail's Archived row still always shows it.
  **Approved**: pending

- **Decision**: Log streams have no Clear, and Clear on data is disabled on a site that is not active.
  **Rationale**: The backend has no route to clear a log stream and refuses data writes on a site that is not active, so the controls match what the backend allows.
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

The feature separates its concerns: the path grammar, the time wording and the settings-form rules are plain modules with no React, the scope and clock live in one provider, and each pane is its own module over the shared data client. Vitest suites cover the grammar, the time wording, the form rules and the list, site view and settings panes; the rail level, the scope clock and the Data card's View dialog have no test of their own, so unit-test coverage is partial. Every failure has a visible place: scope and list errors in the detail panel, write errors beside the act or under the header, destructive-act errors inside their confirms, and the feature guard as its own state. Every icon button and table has an accessible name, and menu triggers announce their value. The URL grammar makes every view linkable. Colours are the theme's `apt-*` tokens only. Authorization is the backend's: the feature shows controls only to a manager, and the backend refuses any write it does not allow. Contrast is partial because the tinted state control and dim captions have not been measured, the open question on `token-contrast`. Strings are English literals with no externalization, so no-hardcoded-strings fails.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2026-12-01 | Mike Fullerton | Point the review-fix vectors 028-033 at their tests |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Review fixes: reserved slugs refused in settings, seed-diffed form, refetch errors inline, empty-state write error, shared template, tone and sweep-step helpers |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial ingredient for the ADH Sites phase 8 feature |
