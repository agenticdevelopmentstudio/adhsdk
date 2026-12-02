
### The feature and its props

- **feature-props**: `AdhSitesFeature` MUST take `workspaceSlug` (the workspace whose sites to show, also the visitor routes' owner handle), `path` (the segments below `/<workspace>/sites`) and `navigate(segments)` (go to new segments below that prefix), and MAY take `ecosystemId` (the ecosystem to show instead of the workspace's; see named-ecosystem-scope).
- **rail-host-boundary**: `AdhSitesFeature` MUST render its body inside `RailHostBoundary`, so the level merges into a host's rail stack when there is one and the feature draws its own stack when there is not.
- **resolve-scope**: The feature MUST resolve its scope with `useSitesScope(workspaceSlug, ecosystemId)`. With no `ecosystemId` it resolves the workspace's infrastructure ecosystem: status `loading` while the ecosystem lookup is pending, `error` when it failed to load, `ready` when it gave an ecosystem id, and `none` otherwise; `canManage` MUST be true only when the status is `ready` and the lookup says the caller manages the ecosystem; `owner` MUST be the workspace slug.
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
- **scope-context**: `SitesScopeProvider` MUST hand every pane the ecosystem id, `canManage`, the owner handle, the workspace slug, a `navigate(view)` that calls the host's `navigate` with `sitesPathOf(view)`, and `now`.
- **one-clock**: `useSitesNow()` MUST return one `now` (epoch ms), set when it mounts and reset to the current time every 30 seconds (`CLOCK_MS`), and clear its interval when it unmounts. `SitesScopeProvider` MUST hold its `now` from `useSitesNow`, and every relative time in the feature MUST be computed from that `now`; the visitor list holds its own from the same hook.
- **context-outside-feature**: `useSitesContext` MUST throw "useSitesContext: a Sites pane rendered outside AdhSitesFeature" when no provider is above it.

### The visitor view

- **visitor-props**: `AdhSitesVisitorFeature` MUST take `owner` (the handle whose sites to show, the `<owner>` in `/<owner>/sites`), `path` (the segments below `/<owner>/sites`), `navigate(segments)` and `signInHref` (the host's sign-in link, returning to this page). It MUST need no workspace, tenant or rail provider above it, and MUST publish no rail level and draw no management control.
- **visitor-routes**: It MUST read the path with `parseSitesPath`: the list (Archived not unfolded) MUST draw the visitor list; a site view MUST draw the visitor site, keyed by the slug; every other view (`archived`, `new`, `new/<template>`, a site's `settings` or `layout`) MUST draw only the not-available state, inside `p-6`, with no site bar and no live page.
- **visitor-owner-name**: The owner MUST be named by `usePublicPrincipal(owner)`'s principal's `displayName`, or `@<owner>` when there is none (loading, missing, error or an empty name). `usePublicPrincipal` MUST answer loading on the render its slug changes, so a page never names one owner under another's handle.
- **visitor-owner-avatar**: The owner's avatar MUST show the principal's `avatarUrl` (with an empty `alt`) when it has one, over a fallback of the owner name's first letter, upper-cased, with any leading `@` dropped.
- **visitor-list**: The visitor list MUST read `useOwnerSites(owner)` and list only the sites whose state is `active`, each as a card in a list named "Sites": a button with the site's `siteDisplayName` that stretches over the card and navigates to `[slug]`, the description when there is one, the visibility chip, and `Updated <agoText>` from `updatedAt` against `useSitesNow()` when there is an `updatedAt`. Above them it MUST draw the header: the avatar (size 14), the owner name as a level-2 heading, and `@<owner> · Sites`.
- **visitor-list-states**: While the list is pending the body MUST read "Loading…"; when it failed, "Couldn't load the sites." with the error's message; with no active site, "Nothing to see here" with `<owner name> has no public sites right now.`. The header MUST stay drawn in each.
- **visitor-site-bar**: The visitor site MUST draw a navigation landmark named "Site" holding the owner's avatar (size 5), a button with the owner name that navigates to `[]`, a `/` hidden from assistive technology, and the site's name in bold: `siteDisplayName` of the owner list's row for the slug, or the slug when the list does not have it.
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
- **list-empty**: With no live sites, the pane MUST show the empty state "No sites yet" with an explanation naming the address `agenticdeveloperhub.com/<owner>/sites/<name>`, the `adh` command line and MCP, a "New site" button, the line "Or start from a template", and starter buttons for the Progress, Checklist, Run monitor and Status page templates, each named from the catalog.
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
- **member-view**: The member view MUST name the site from the visitor list (the same query the rail reads), show no controls and no banner, and draw `LiveSite` with the target `{ kind: "visitor", owner, slug }`.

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
- **general-card**: The General card MUST hold Title (input), Slug (input prefixed by `agenticdeveloperhub.com/<owner>/sites/`, with the hint "Changing the slug changes the address. The old one stops working."), Description (two-row textarea) and Theme (radio group of "FishLamp · dark", "FishLamp · light" and "Follow the visitor").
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
- **slug-reserved**: The slugs `settings`, `catalog`, `validate`, `new` and `archived` MUST be reserved (`RESERVED_SITE_SLUG_SET`, in `site-slug.ts`). The set MUST be built by spreading `RESERVED_SITE_SLUGS` from `sites-path.ts` and adding `settings`, `catalog` and `validate`, never by restating the grammar's own segments.
- **slug-from-title**: `siteSlugFromTitle(title)` MUST lower-case the title, turn each run of characters outside `[a-z0-9]` into one hyphen, trim hyphens from both ends, cut to 64 characters and strip a hyphen left at the cut, and give `site` when nothing is left. It MUST drop accented and non-Latin letters rather than fold them, as the backend does.
- **slug-problem**: `siteSlugProblem(slug, taken)` MUST give, checking in this order, "Use lower-case letters, digits and hyphens." for a slug the pattern refuses, "That address is reserved." for a reserved slug, "A site already uses that address." for a slug in `taken`, and `null` otherwise.

### The new site wizard

- **wizard-steps**: `NewSiteWizard` MUST be a dialog whose steps are Starting point, Name, Arrange, Access and lifespan, and Done, shown in a step track labelled "Starting point", "Name", "Arrange (Custom only)", "Access and lifespan" and "Done". Each step MUST carry its heading and line: "Choose a starting point" / "Pick a template, or build the page yourself. You can change the layout later."; "Name" / "The title is shown on the page. The slug is its address."; "Arrange" / "Add elements from the left, order them in the middle, and set the selected one on the right."; "Access and lifespan" / "Who can open the site, and how long it stays live."; and "Done" / "<title> is live. Push data to it and the page updates.". On a phone the dialog MUST be a sheet.
- **wizard-initial-template**: Given an `initialTemplateKey` the catalog knows, the wizard MUST open on Name with that template chosen; an unknown key MUST be ignored and the wizard open on Starting point.
- **wizard-start**: The Starting point step MUST show `SiteTemplateGallery`, and Next MUST be disabled until a choice is made.
- **wizard-slug**: On Name, the slug MUST follow `siteSlugFromTitle(title)` until the slug field is edited by hand, and then keep what was typed. Its problem MUST be `siteSlugProblem` against the taken slugs, or "A site already uses that address." for a slug the server has refused as taken.
- **wizard-address**: The slug field MUST be prefixed by `<host>/<workspace>/sites/`, from the page's own origin read on the client. Under it, a good slug MUST read "Your site will be at <url> · ✓ available"; a bad one MUST show its problem as an error and mark the field invalid.
- **wizard-name-next**: Next on Name MUST be disabled while the title is blank or the slug has a problem, and MUST go to Arrange for Custom and to Access and lifespan for a template. The description is optional.
- **wizard-arrange**: The Arrange step MUST show `SiteArranger` over a document that starts empty. Next MUST be disabled while the page has no element or a check is running, reading "Checking…" while it runs. Next MUST check the document with `validateManagedSiteDocument`: a valid document MUST go to Access and lifespan; an invalid one MUST stay and list "The page can't be saved yet:" with each fault named `<Element name> (<id>)` (or "Page" when its pointer names no element) and its message, plus "More problems were found than are listed." when truncated. A failed check MUST show its message, or "Couldn't check the layout.".
- **wizard-access**: The Access and lifespan step MUST hold `SiteVisibilityField` and `SiteLifespanFields`, starting at Ecosystem with a 24-hour inactivity timer that restarts on push and a 24-hour archive timer.
- **wizard-back**: Back MUST walk the steps in reverse, skipping Arrange for a template.
- **wizard-create**: "Create site" MUST call `create` with the trimmed title, the slug, the visibility, the lifespan, the trimmed description only when it is not blank, and either the arranged `document` (Custom) or the `templateKey` (a template), never both. While it is pending both buttons MUST be disabled and Create MUST read "Creating…".
- **wizard-create-refused**: A create refused with code `slug_taken` MUST mark that slug taken and return to Name, where it shows as the slug's problem. Any other failure MUST show its message on the Access and lifespan step.
- **wizard-done**: Done MUST show code snippets labelled "Site address" (the site's URL), "Set a value" (`sitePushCommands`'s `dataPut`) and, only when it is not null, "Append a log line" (`logAppend`); the line "Models can do the same through MCP: the hub's MCP server has the same set-data and append-log tools."; and a lifespan line: "This site stays active until you make it inactive." with no inactivity timer, "This site goes inactive <span> after its last data push." when it restarts on push, and "This site goes inactive <span> after it was created." otherwise. Its buttons MUST be an outline Settings and an Open site, each calling `onCreated` and then navigating to the new site's settings or page.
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

- **push-target**: `sitePushCommands({ ecosystemId, slug, document, sampleData })` MUST address the site as `-E <ecosystemId> <slug>`, each a shell word, single-quoted unless it is made only of letters, digits and `_./:@%+=-`.
- **push-data**: `dataPut` MUST read `adh sites data put <target> <key> '<json>'`, where the key is the first segment of the first `$data` pointer in page order (unescaped), or `<key>` when the page reads no data, and the JSON is the sample's whole value at that key, or `{}` when the sample has none, single-quoted for a POSIX shell.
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

