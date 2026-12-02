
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

