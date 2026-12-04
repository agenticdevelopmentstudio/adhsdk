---
id: c476a083-02a4-44ae-ba3e-2544f7dfb3ee
title: "ADH Sites Feature"
type: ingredient
version: 2.1.1
status: review
language: en
created: 2026-12-01
modified: 2026-12-03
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

The feature is built to the hub's hierarchical-topic-detail rules ([adhsdk.recipe.ui.blocks.hierarchical-topic-detail](cookbook:0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8)): the list is the rail, a row carries no subtitle, a site's frame draws from its row at once, and the button bar sits in the detail pane under the title row. Its settings open in the settings dialog ([adhsdk.recipe.ui.blocks.settings-dialog](cookbook:3dadb531-590c-421d-910b-7b1363b54a6d)) and the new site wizard is a multi-step dialog ([adhsdk.recipe.ui.blocks.multi-step-dialog](cookbook:fe16d4e0-8d92-4c13-a273-2abadb1707c2)). This shape is the adh-sites-ui redesign of 2026-12-03; the earlier list table, header controls, settings page and layout page are gone.

A site's public address is `/<ecosystem handle>/sites/<site slug>`. The handle names the site's ecosystem, not the workspace; the two are the same word only for a workspace's own ecosystem. The backend answers every site with `address: { ecosystem, site, path }`, and the feature builds an address from that, or from the scope's `siteHandle`, never from the workspace slug. A site slug is unique within its ecosystem. No pane changes a handle.

- **The scope.** `useSitesScope` resolves the workspace's infrastructure ecosystem through `useWorkspaceDefaultEcosystemId`. The sites live in that ecosystem. A caller who manages it (`canManage`) reads the manager routes and sees every control; a plain member reads the visitor list for the workspace's handle and sees no controls. The scope also carries `siteHandle`, the ecosystem's handle in its sites' addresses.
- **The visitor view.** `AdhSitesVisitorFeature` takes the owner's handle, the path, `navigate`, the host's sign-in link and, optionally, `onMoved`, which it calls with a site's current path when the site asked for is served at another address now. It draws the owner's header (avatar and name from `usePublicPrincipal`) over a card per active site the visitor may see, or one site under a slim owner and title bar through `LiveSite`'s visitor routes. Every other path, and a site the visitor may not see, draws "This site is not available", with a Sign in link for a signed-out visitor. It has no rail level, no management control and no workspace or tenant context.
- **The rail level.** The feature publishes one "Sites" level into the hub's rail stack (`StackLevels`): a row per live site, named by its title with a state icon and no subtitle, and, for a manager, an "Archived (N)" row at the end. The list toolbar's + creates a site. Choosing a site opens a child level of three topics for a manager: Page, Data and Files. With no rail host above it, `RailHostBoundary` draws the stack itself.
- **The path grammar.** `parseSitesPath` and `sitesPathOf` turn the segments below `/<workspace>/sites` into one of its views, and back: the list, the archived detail, the new site wizard (optionally with a template chosen), a site's page, its data, its files, and its settings or layout (both the settings dialog over the page). They are plain functions so a host's server page can read the same grammar.
- **The select hint.** With nothing selected the detail shows the shared select hint, or the "No sites yet" empty state when there are no live sites. There is no list table in the detail.
- **A site.** Every topic of a site draws a title row (`<Topic> (<site name>)`) and a button bar under it. On Page the bar is the site's (Deactivate or Activate, Extend, Open in new tab, Settings…), followed by a read-only summary line of the site's state, visibility, lifespan, template, last data and address, and `SiteViewPane` draws the page under it through `LiveSite` from `@adh-sdk/site-renderer/live`. On Data and Files the bar holds only that table's row actions, and `SiteDataPane` and `SiteFilesPane` draw full-pane tables under it. A member sees only the page.
- **The settings dialog.** `SiteSettingsDialog` opens over the page with General, Access, Lifespan, Layout and a Danger zone, one draft, and Cancel then Save. Save sends one PATCH carrying only the changed fields, built by the plain functions in `site-settings-form.ts`. The Layout section is the arranger (`SiteArranger`) over the draft's document.
- **Archived.** The "Archived (N)" row opens a detail of its own: a bar with Activate, Delete… and the retention setting, and a selectable table of the archived sites.
- **The new site wizard.** `NewSiteWizard` is a dialog over the select hint that walks a manager through a starting point (`SiteTemplateGallery`), a name and slug, an arrangement of the page (`SiteArranger`, for Custom only), access and lifespan (`SiteVisibilityField`, `SiteLifespanFields`), and a Done step with the commands that push data to the new site.
- **Waiting states.** A site with a page and no data shows, for a manager, what each part of the page needs and the command that sends it; a visitor sees one plain empty state and never a command or a hole.

The arranger rests on plain modules with no React: `site-document-edit.ts` (pure edits of a page document, held to the catalog's rules), `site-prop-kind.ts` (which field draws a catalog prop), `site-slug.ts` (the slug grammar and the slug a title gives), `site-push-commands.ts` (the Done step's and the waiting states' `adh` commands, per part of the page) and `site-file-accept.ts` (which files the Files topic takes).

All reads and writes go through `@adh-sdk/data/adh-sites` (`useManagedSites`, `useManagedSite`, `useOwnerSites`, `useSitesSettings`, `useSiteEcosystemAddress`, `useManagedSiteFiles`, `useAdhSiteMutations`, `validateManagedSiteDocument`, `siteRefusalCode`, `fetchSiteData`, `fetchSiteLogStreams`, `isSitesFeatureOff`); the feature makes no request of its own. The element catalog, its rules and the templates come from `@adh-sdk/site-renderer`. Relative times come from `site-time.ts`, read against one clock (`useSitesNow`) that the scope provider, and the visitor list, tick every 30 seconds. The package's public exports are `AdhSitesFeature`, `AdhSitesVisitorFeature`, `NewSiteWizard`, `SiteArranger`, `SiteSettingsDialog` and `SiteFilesPane` with their props types, the path grammar (`parseSitesPath`, `sitesPathOf`, `SitesView`), the slug rules (`siteSlugFromTitle`, `siteSlugProblem`, `SITE_SLUG_PATTERN`, `SITE_SLUG_MAX`, `RESERVED_SITE_SLUG_SET`), the document edits (`emptySiteDocument`, `cloneSiteDocument`, `newSiteElementId`, `canAddSiteElement`, `addSiteElement`, `moveSiteElement`, `shiftSiteElement`, `removeSiteElement`, `setSiteElementProp`, `siteElementRows`, `siteElementDataKey`, `siteElementAtPointer`, `SiteElementRow`), `sitePushCommands` and `sitePartCommands`, and the time wording (`agoText`, `untilText`, `lifespanText`, `summaryLifespanText`, `spanLabel` and their types).
## Behavioral Requirements

### The feature and its props

- **feature-props**: `AdhSitesFeature` MUST take `workspaceSlug` (the workspace whose sites to show, also the visitor routes' owner handle), `path` (the segments below `/<workspace>/sites`) and `navigate(segments)` (go to new segments below that prefix), and MAY take `ecosystemId` (the ecosystem to show instead of the workspace's; see named-ecosystem-scope) and `onMoved(path)` (see **member-moved**).
- **rail-host-boundary**: `AdhSitesFeature` MUST render its body inside `RailHostBoundary`, so the level merges into a host's rail stack when there is one and the feature draws its own stack when there is not.
- **resolve-scope**: The feature MUST resolve its scope with `useSitesScope(workspaceSlug, ecosystemId)`. With no `ecosystemId` it resolves the workspace's infrastructure ecosystem: status `loading` while the ecosystem lookup is pending, `error` when it failed to load, `ready` when it gave an ecosystem id, and `none` otherwise; `canManage` MUST be true only when the status is `ready` and the lookup says the caller manages the ecosystem; `owner` MUST be the workspace slug. `owner` is the handle a member's list is read by and MUST NOT be used as a site's address (see **site-handle**).
- **named-ecosystem-scope**: When the host passes `ecosystemId` (a product's Sites row opens the feature on that ecosystem), the scope MUST be `ready` at once with that ecosystem id, `canManage` true and `owner` the workspace slug, and the manager routes MUST read that ecosystem rather than the workspace's. The host MUST render it only for a caller who manages that ecosystem.
- **manager-reads**: For a manager the feature MUST read the ecosystem's live sites with `useManagedSites(ecosystemId)` and its archived sites with `useManagedSites(ecosystemId, "archived")`, and MUST NOT read the visitor list.
- **member-reads**: For a member (scope ready, not a manager) the feature MUST read the visitor list with `useOwnerSites(owner)` and MUST NOT read the manager routes; the member's archived list MUST be empty.
- **filter-archived-from-live**: The live list MUST exclude every site whose state is `archived`, whichever list it came from.
- **detail-loading**: While the scope or the live list is loading, the detail panel MUST show a skeleton, "Loading sites…" with "Reading this workspace's sites.", and a site path MUST draw its frame from the list row as soon as the row is in memory (**frame-from-row**).
- **detail-scope-error**: When the scope or the live list failed to load, the detail panel MUST show the shared empty state "Couldn't load this workspace's sites" with what happened in a sentence (as "The hub did not answer (503). Nothing was changed.") and a "Try again" button that runs the failed read again.
- **detail-no-ecosystem**: When the scope is `none` or has no ecosystem id, the detail panel MUST show "This workspace has no ecosystem yet." with "Sites live in the workspace's ecosystem, so there is nowhere to keep one.".
- **detail-feature-off**: When the list's error satisfies `isSitesFeatureOff` (404 `feature_not_enabled` or 403 `feature_removed`), the detail panel MUST show "Sites isn't turned on for this workspace" (with a named `ecosystemId`, "Sites isn't turned on for this ecosystem") with "Sites is a feature of the workspace's ecosystem. Someone who manages the ecosystem can turn it on under Ecosystems, in the ecosystem's Features." and an "Open Ecosystems" button that goes to the ecosystem in Ecosystems, and the rail level MUST list no rows.
- **detail-route-view**: Once the scope is ready and the feature is on, the detail panel MUST draw, inside `SitesScopeProvider`, the pane the path names, each keyed by the slug: the select hint or the empty list for the list view (**select-hint**, **list-empty**); the archived detail for the archived view (**archived-view**); `SiteViewPane` for a site view; `SiteDataPane` and `SiteFilesPane` for a site's data and files views; and, for a settings or layout view, `SiteViewPane` with `SiteSettingsDialog` over it (**settings-dialog**).
- **new-view**: For the new view the detail panel MUST draw the select hint (or the empty list) and, only for a manager, `NewSiteWizard` over it, keyed by the template key (or the empty string), given the template key as `initialTemplateKey`, the taken slugs, and an `onClose` that navigates to the list. A member at the new view MUST see the select hint only.
- **taken-slugs**: The slugs handed to the wizard MUST be those of every live and every archived site the feature has read.
- **site-handle**: The first segment of a site's address, `/<siteHandle>/sites/<slug>`, MUST be the ecosystem's handle, never the workspace slug (the two are the same word only for a workspace's own ecosystem). `AdhSitesFeature` MUST read it for a manager with `useSiteEcosystemAddress(ecosystemId)`; the scope's `siteHandle` is that read's `handle`, and until it lands (and for a member, who makes no such read) it MUST be the workspace slug for the workspace's own ecosystem, and `undefined` for an ecosystem the host named with `ecosystemId`, so a pane shows no address, or `…` in place of the handle, rather than the workspace's. When that read fails and there is no handle to show, the detail panel MUST say so above the pane in an `ErrorText`: "Couldn't read this ecosystem's site address: <the error>".
- **scope-context**: `SitesScopeProvider` MUST hand every pane the ecosystem id, `canManage`, the owner handle, `siteHandle` (see **site-handle**), the workspace slug, a `navigate(view)` that calls the host's `navigate` with `sitesPathOf(view)`, and `now`.
- **one-clock**: `useSitesNow()` MUST return one `now` (epoch ms), set when it mounts and reset to the current time every 30 seconds (`CLOCK_MS`), and clear its interval when it unmounts. `SitesScopeProvider` MUST hold its `now` from `useSitesNow`, and every relative time in the feature MUST be computed from that `now`; the visitor list holds its own from the same hook.
- **context-outside-feature**: `useSitesContext` MUST throw "useSitesContext: a Sites pane rendered outside AdhSitesFeature" when no provider is above it.

### The visitor view

- **visitor-props**: `AdhSitesVisitorFeature` MUST take `owner` (the handle whose sites to show, the `<owner>` in `/<owner>/sites`), `path` (the segments below `/<owner>/sites`), `navigate(segments)` `signInHref` (the host's sign-in link, returning to this page) and, optionally, `onMoved(path)` (see **visitor-moved**). The owner is an ecosystem's site handle or a workspace's handle (its own ecosystem, and every site's address before migration 0341). It MUST need no workspace, tenant or rail provider above it, and MUST publish no rail level and draw no management control.
- **visitor-routes**: It MUST read the path with `parseSitesPath`: the list (Archived not unfolded) MUST draw the visitor list; a site view MUST draw the visitor site, keyed by the slug; every other view (`archived`, `new`, `new/<template>`, a site's `settings`, `layout`, `data` or `files`) MUST draw only the not-available state, inside `p-6`, with no site bar and no live page.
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

- **level-identity**: The level MUST have id `adh-sites`, title "Sites" and item noun "site". It MUST NOT pass `overview: false`: with nothing selected the detail is the select hint (**select-hint**).
- **level-rows**: Each live site MUST be a row whose id is the slug, whose label is `siteDisplayName(site)` (the title, or the slug when the title is empty), and which carries no subtitle of any kind (hierarchical-topic-detail `no-row-subtitles`): no template, state, slug or time. Its icon MUST show the state by shape as well as colour, with an accessible name: a filled dot (green, named "Active") for `active` and a pause mark (orange, named "Inactive") for `inactive`. Template and state are told in the site's summary line (**summary-line**).
- **template-name**: A template name MUST be the catalog name of the site's `templateKey` from `siteTemplates`, or "Custom" when the key is null or not in the catalog, read through the one shared `siteTemplateName` (`site-badges.tsx`) by the summary line, the Archived table and the wizard alike.
- **archived-row**: For a manager the level MUST end with a non-record row (hierarchical-topic-detail `end-with-non-record-rows`) of id `@archived`, labelled `Archived (<count>)` with an archive icon, drawn even when the count is zero, under a divider after the last site row; with no live sites the Archived row is the only row and no divider is drawn. A member's level MUST have no Archived row. Archived sites MUST NOT appear as rows of the level.
- **level-rows-gated**: The level MUST list no rows until the scope is ready, and none when the feature is off.
- **level-selection**: The selected row MUST be the slug for a site's view, any of its topics, its settings or its layout; `@archived` for the archived view when the caller is a manager; and none otherwise (the new view included).
- **level-select**: Choosing the `@archived` row MUST navigate to `["archived"]`; choosing a site row MUST navigate to `[<slug>]`; clearing the selection MUST navigate to `[]`.
- **level-empty-label**: The level's empty label MUST be "Loading…" while the list is pending and the scope is ready, and "No sites yet" otherwise.
- **level-busy**: The level MUST show busy while the scope is loading or either list query is fetching.
- **level-new**: The level MUST pass `onNew` with `newLabel: "New site"`, so the list toolbar's + creates a site, and MUST keep the list's Filter like every other list. It MUST draw no title action of its own (the former `NewSiteTool` is gone). For a manager + MUST navigate to the new view. For a member + MUST be disabled, with the tooltip "Only people who manage this workspace's sites can create one"; until the scope resolves it MUST be disabled with no tooltip.
- **level-prefetch**: The level MUST pass `onPrefetch`, which warms the site's read when a row is hovered or focused, so the frame and page are ready when it is chosen (hierarchical-topic-detail `draw-frame-first`).

### A site's topics

- **site-topics**: For a manager, choosing a site MUST open a child level of three topics, in this order: Page (id `page`), Data (id `data`) and Files (id `files`), each a row of an icon and its name, with no subtitle. Page MUST be selected for `[<slug>]` and for its settings and layout; Data for `[<slug>, "data"]`; Files for `[<slug>, "files"]`. Choosing Page MUST navigate to `[<slug>]`, Data to `[<slug>, "data"]` and Files to `[<slug>, "files"]`.
- **member-topics**: A member's site MUST open no child level: the member's detail is the site's page alone.
- **topic-titles**: Each topic's pane title MUST read `<Topic> (<site name>)`, as "Page (Narratives run)", "Data (Narratives run)" and "Files (Narratives run)", where the site name is `siteDisplayName(site)`.
- **topic-frame**: Every topic of a site MUST draw a button bar directly under its title row, then the topic's own body. The Page topic's bar is the site's button bar (**button-bar**), followed by the summary line (**summary-line**). The Data and Files topics' bars hold only their own row actions (**data-bar**, **files-bar**), with none of the site's buttons, no "Settings…" and no summary line, as the approved site-detail mockup draws them; the site's actions and Settings… are one click away on Page.

### The path grammar

- **parse-list**: `parseSitesPath` MUST return `{ kind: "list" }` when no non-empty segment remains.
- **parse-archived**: `parseSitesPath` MUST return `{ kind: "list", archived: true }` when the first segment is `archived`, whatever follows it; no site is addressable by the slug `archived`.
- **parse-new**: `parseSitesPath` MUST return `{ kind: "new" }` when the first segment is `new` and nothing follows, and `{ kind: "new", templateKey }` when a second segment follows; no site is addressable by the slug `new`.
- **parse-settings**: `parseSitesPath` MUST return `{ kind: "settings", slug }` when the second segment is `settings`.
- **parse-layout**: `parseSitesPath` MUST return `{ kind: "layout", slug }` when the second segment is `layout`. The layout view opens the settings dialog on its Layout section; it is kept as a path so an old link still lands on the layout.
- **parse-data**: `parseSitesPath` MUST return `{ kind: "data", slug }` when the second segment is `data`.
- **parse-files**: `parseSitesPath` MUST return `{ kind: "files", slug }` when the second segment is `files`.
- **parse-site**: `parseSitesPath` MUST return `{ kind: "site", slug }` for any other first segment, ignoring a second segment other than `settings`, `layout`, `data` or `files`.
- **parse-drop-empty**: `parseSitesPath` MUST drop empty segments before reading, and MUST ignore everything past the second segment.
- **reserved-slugs**: `sites-path.ts` MUST export `RESERVED_SITE_SLUGS` (`archived` and `new`, the first segments the grammar keeps for itself) and `isReservedSiteSlug(slug)`, true only for those. `settings`, `layout`, `data` and `files` are only ever second segments, so the grammar does not reserve them. The backend refuses `archived`, `new` and `settings` as slugs, with `catalog`, `validate` and `address` (`422 slug_reserved`, adhbackend `RESERVED_SITE_SLUGS` in `src/adh/src/lib/sites/model.ts`); `layout`, `data` and `files` are reserved nowhere and are valid slugs.
- **path-of**: `sitesPathOf` MUST return `[]` for the list (and for the list with `archived: false`), `["archived"]` for the list with `archived: true`, `["new"]` for the new view with no template key or an empty one, `["new", templateKey]` for one with a key, `[slug]` for a site, `[slug, "settings"]` for settings, `[slug, "layout"]` for the layout, `[slug, "data"]` for its data and `[slug, "files"]` for its files, so `parseSitesPath(sitesPathOf(view))` equals `view`.

### Time wording

- **duration-unit**: A duration MUST read in its largest whole unit, rounded down: `<n> s` under a minute, `<n> min` under an hour, `<n> h` under a day, and `<n> day` or `<n> days` from a day up. A negative duration MUST read as zero.
- **until-floor**: `untilText(iso, now)` MUST never read below `1 min`: a time within the coming minute, or already past, reads `1 min`.
- **ago-text**: `agoText(iso, now)` MUST read `<duration> ago`, a time slightly in the future MUST read `0 s ago`, and `null` MUST read `—`.
- **next-sweep-step**: `nextSweepStep(site)` MUST read the site's `schedule` in the order `deletesAt`, `archivesAt`, `inactivatesAt` and return the first set as `{ act: "delete" | "archive" | "inactivate", at }`, or `null` when none is set. Every place that words the next sweep action (the summary line, the Lifespan section and the Archived table) MUST branch on it.
- **lifespan-text**: `lifespanText(site, now)` MUST word `nextSweepStep(site)`, giving `deletes in <until>` (tone `danger`), `archived in <until>` (tone `warn`) or `inactive in <until>` (tone `muted`), and `no timer` (tone `dim`) when it is `null`.
- **span-label**: `spanLabel(minutes)` MUST name a span in days when it is more than one day and a whole number of days, in hours when it is a whole number of hours (so one day is `24 hours`), and in minutes otherwise, pluralising the unit unless the count is one; with `singular: true` it MUST never pluralise.
- **tone-colours**: Wherever a lifespan is drawn, the colour MUST come from the shared `LIFESPAN_TONE_CLASS` in `site-time.ts`: tone `muted` MUST use `text-apt-text-muted`, `warn` `text-apt-orange`, `danger` `text-apt-red` and `dim` `text-apt-text-dim`.
- **summary-lifespan**: `summaryLifespanText(site, now)` MUST word `nextSweepStep(site)` for the summary line, giving `Deleted in <until>` (tone `danger`), `Archived in <until>` (tone `warn`) or `Goes inactive in <until>` (tone `muted`), and `Never goes inactive` (tone `dim`) when it is `null`.

### The select hint and the empty list

- **select-hint**: With nothing selected and at least one live site, the detail MUST show the shared `TopicSelectHint`. For a manager it reads "Select a site to view or edit it here." with "A site is a small live page that you or your models publish and feed with data. Pick one from the list, or add one with + in the list's toolbar."; for a member, "Select a site to view it here." with "These are the sites this workspace shares with you.". It MUST draw no table, heading, counts or row buttons: the list is the rail.
- **list-empty**: With no live sites, the detail MUST show the shared empty state "No sites yet" with "A site is a small live page at <address>. You pick a starting layout, then push data to it from the `adh` command line or from a model through MCP. The page updates as the data arrives.", where the address is `agenticdeveloperhub.com/<siteHandle>/sites/<name>` (`…` in place of the handle while `siteHandle` is undefined), and one action, "New site". That action and the list's + MUST be the only New site buttons: the starter templates are the wizard's first step and MUST NOT be repeated here.
- **list-create-buttons**: For a manager, "New site" MUST navigate to `{ kind: "new" }`. For a member it MUST be disabled inside an element titled "Only people who manage this workspace's sites can create one", with the accessible name "New site (Only people who manage this workspace's sites can create one)".

### Archived

- **archived-view**: For a manager, `["archived"]` MUST draw the archived detail, titled "Archived", with its own button bar and a full-pane table. A member at that path MUST see the select hint.
- **archived-bar**: The bar MUST hold Activate and Delete…, which act on the selected rows and are disabled while no row is selected, and, at the right, "Delete after: <N day(s)>…" (`…` for N until the ecosystem's settings load, and disabled until then), which opens the retention dialog (**archived-delete-after-edit**).
- **archived-columns**: The table (accessible name "Archived sites") MUST let rows be selected, and MUST show Site (title or slug, with `/<slug>` beneath in mono), Template, Archived (`archived <agoText of stateChangedAt>`, or `—` when it is null) and Deletes (`deletes in <untilText of schedule.deletesAt>`, or `—` when it is null). Rows MUST carry no buttons.
- **archived-foot**: Under the table the pane MUST read "<n> archived site(s) · They do not serve and refuse data · Each is deleted <N day(s)> after it was archived".
- **archived-empty**: With no archived sites the pane MUST show the shared empty state "No archived sites" with "A site moves here when it is archived, by you or by its lifespan. It can be activated again until it is deleted.", and the bar's row actions MUST be disabled.
- **archived-activate**: Activate MUST call `setState(active)` for each selected site and be disabled while any of those calls is pending. An activated site leaves this table and returns to the rail.
- **archived-delete-confirm**: Delete… MUST open a destructive confirm titled `Permanently delete <site name>?` (or `Permanently delete <n> sites?` for several) saying "Deleting a site deletes its page, data, logs and files. This cannot be undone." with Cancel and "Permanently delete"; confirming MUST call `remove` for each selected site and close only on success; a failure MUST show in the confirm; Cancel MUST close it and clear the error.
- **archived-delete-after-edit**: The retention dialog MUST be titled "Delete archived sites after" with "Applies to every site in this workspace.", a Days number input (minimum 1, maximum 90, step 1) seeded with the current value and the hint "Between 1 and 90. Sites already archived keep the date they were given.", and Cancel then Save. Save MUST be enabled only for a whole number from 1 to 90 that differs from the saved value while no save is pending, MUST call `saveSettings({ archivedDeleteAfterDays })`, and close the dialog on success. A failed save MUST show its message above the footer.
- **archived-error**: A failed Activate MUST show its message in the pane's one write-error line, above the table.

### A site's page

- **view-by-role**: `SiteViewPane` MUST draw the managed view for a manager and the member view for a member.
- **view-title-row**: The pane's title row MUST hold the title (**topic-titles**), the stack's actions slot, API and help, and nothing else (detail-header `title-row-contents`): no state control, visibility, lifespan, Extend, Edit layout, Settings or Close. It MUST be hoisted into the detail header through `useDetailTitle` when the stack has one, and drawn as a heading at the top of the pane otherwise.
- **frame-from-row**: The title row, the button bar and the summary line MUST draw at once from the site's row in the live list (`placeholderData`), before the site's own read returns; only the page body waits for its read (hierarchical-topic-detail `draw-frame-first`).
- **managed-read**: The managed view MUST read the site with `useManagedSite(ecosystemId, slug)` and draw `LiveSite` with the target `{ kind: "manager", ecosystemId, slug }` under the summary line.
- **summary-line**: For a manager, under the Page topic's button bar, the pane MUST draw a read-only summary line of facts, none of them a control: the state ("Active", "Inactive" or "Archived"), the visibility ("Ecosystem", "Hub" or "Public"), the lifespan in its tone (**summary-lifespan**), the template name (**template-name**), "Last data <agoText of lastActivityAt>" (or "No data yet" when it is null), and the site's address (`agenticdeveloperhub.com` plus its `address.path`) with a copy control named "Copy address". Changing any of them is done in Settings.
- **inactive-notice**: Over an inactive site the pane MUST show a notice under the summary line: "This site is inactive. Visitors see "not available" and data pushes are refused until it is activated.". Over an active site it MUST draw nothing there. The notice MUST carry no button: Activate is in the bar.
- **managed-errors**: The managed view MUST show, under the summary line, the message of whichever of `setState`, `update` and `extend` failed most recently (by submission time). A read that fails with a status other than 404 MUST show the shared empty state "Couldn't load this site" with the error in a sentence and a "Try again" button, in place of the page, only when no site is cached; when a background refetch fails with the site still cached, the frame and `LiveSite` MUST stay on screen and the error MUST show inline above the page.
- **missing-site**: A managed read that fails with 404, or a member's loaded list that has no site with the slug, MUST show the shared empty state "This site doesn't exist" with "There is no site at /<slug> in this workspace. It may have been deleted, or the address may be mistyped." and a "Back to Sites" button that navigates to the list.
- **member-view**: The member view MUST name the site from the visitor list (the same query the rail reads) with `ownerSiteAt(list, owner, slug)`, show no button bar, no summary line and no notice, and draw `LiveSite` with the target `{ kind: "visitor", owner, slug }`, where `owner` is that site's own `address.ecosystem` once the list names it and it has an `address`, and the workspace's handle otherwise. With an `onMoved` given, the member's rail MUST show every row of the list, so a site of another ecosystem that shares a slug with one of the workspace's own stays reachable: a row whose address is elsewhere (`pathElsewhere(row, owner)` not null) MUST open with `onMoved(path)` (its rail id is that path, which starts with `/` and so never matches a slug), and every other row opens its site view by slug. With no `onMoved`, a row can open only by its slug below the workspace, so the rail MUST show one row per slug, `ownerSitesBySlug(list, owner)`: the workspace's own site when it holds the slug, else the first.
- **member-moved**: On a site view, with no `ecosystemId` and an `onMoved` given, `AdhSitesFeature` MUST read `useOwnerSites(workspaceSlug.toLowerCase())` and pick the site with `ownerSiteAt(list, owner, slug)` as **visitor-moved** does. When that `movedTo` is not null (a site of another ecosystem the workspace owns, asked for at the workspace's old address `/<workspace>/sites/<slug>`, which was every site's address before migration 0341), it MUST call `onMoved(movedTo)` once per address, however often the host redraws with a new `onMoved` (it MUST read the latest through a ref), and the detail panel MUST draw "Loading…" meanwhile. It MUST decide only from settled reads: not while the scope is loading, while the owner list has no answer or is re-reading (a write only invalidates it, so a stale cached list is served meanwhile), or, for a manager, while the managed or archived list is pending or re-reading. It MUST NOT call `onMoved`, nor draw that "Loading…", for a site the workspace itself holds (`ownerSiteAt` prefers it), for a manager whose managed or archived list holds the slug (those lists, not the owner list, know what the manager's ecosystem holds, including a site just created or renamed), on a list or any non-site view, or when `ecosystemId` is given; and with no `onMoved` it MUST NOT make that read.

### The button bar

- **button-bar**: For a manager, a site's Page topic MUST carry the site's button bar in the detail pane, directly under the title row (hierarchical-topic-detail `place-button-bar-under-title-row`), every button labelled (button-bar `view-panes-have-a-bar`). In order it MUST hold: Deactivate on an active site, or Activate on an inactive one; Extend, only while the site is active; "Open in new tab"; and, at the right, "Settings…" (button-bar `settings-at-the-right`). A member's page MUST have no bar.
- **bar-state**: Deactivate MUST call `setState(inactive)` and Activate `setState(active)`, at once, without a confirm: both are undone by the other.
- **extend-control**: Extend MUST be a menu offering "Restart the <span, singular> timer" (or "Restart the timer" when the inactivity timer is off), which calls `extend`, and, only when the inactivity timer is on, "Never go inactive", which calls `update` with `{ lifespan: { inactiveAfterMinutes: null } }`. It MUST be the bar's only menu.
- **open-in-new-tab**: "Open in new tab" MUST open the site's public address in a new browser tab.
- **open-settings**: "Settings…" MUST navigate to `[<slug>, "settings"]`, which opens the settings dialog over the page (**settings-dialog**).
- **controls-busy**: While any of `setState`, `update` or `extend` is pending, Deactivate or Activate and Extend MUST be disabled.

### The settings dialog

- **settings-dialog**: `[<slug>, "settings"]` and `[<slug>, "layout"]` MUST draw the site's Page topic with `SiteSettingsDialog` open over it, built to the settings-dialog block recipe: one modal, 960 by 736 CSS pixels capped to the window, the site and its frame visible behind it, the selection and breadcrumb unmoved. `settings` MUST open it on General and `layout` on Layout. Closing it MUST navigate to `[<slug>]`. There MUST be no "Close settings", no "Close layout", no Discard and no "Save changes" anywhere, and no full-page settings or layout pane.
- **settings-manager-only**: For a member, `[<slug>, "settings"]`, `[<slug>, "layout"]`, `[<slug>, "data"]` and `[<slug>, "files"]` MUST draw the member view of the site with no dialog and no `SiteDataPane` or `SiteFilesPane`; the panes **detail-route-view** names for those views are a manager's only.
- **settings-header**: The dialog MUST be titled "Site settings" with the site name beneath, and a help control.
- **settings-sections**: The section list MUST hold, in order, General, Access, Lifespan, Layout and, under a divider, Danger zone. Each section MUST open with its line: General "How the site is named and how it looks."; Access "Who can open the site."; Lifespan "When the site goes inactive and when it is archived." followed by the next sweep action from `nextSweepStep` ("It will be deleted in …", "It is inactive now and is archived in …", "It now goes inactive in …", or "It is set never to go inactive."); Layout "What the page shows and in what order. Saved with the rest of the settings."; Danger zone "These act at once, after a confirmation. They are not part of Save.".
- **settings-draws-at-once**: The dialog MUST draw at once, seeded from the site's row in the live list, while the site's own read finishes; a field the row does not carry (the document, for Layout) MUST show its section's loading state until the read lands.
- **form-from-site**: The draft MUST open with the site's title, slug, description, colour mode as the theme, visibility, `restartOnPush`, each timer's on/off from whether its minutes are null, each timer's span from its minutes or 1440 (24 hours) when it is off, and a copy of the site's document (or an empty document when it has none that can be read).
- **form-seed**: The dialog MUST keep the site it was seeded from and diff against that seed, not the latest read, so a background refetch that brings someone else's change never turns an untouched field into an edit that would revert it.
- **patch-only-changes**: `patchFromForm` MUST return a body holding only the fields that differ from the seed site, and `undefined` when none differ. Title and slug MUST be compared and sent trimmed; a theme change MUST send `themeKey: "fishlamp"` with the chosen `colorMode`; a timer turned off MUST send `null`; `lifespan` MUST carry only its changed fields and be left out when none changed; a changed layout MUST send `document`, leaving the site's template key alone.
- **settings-footer**: The footer MUST hold Cancel then Save, at the bottom right. Save MUST be disabled while the patch is `undefined`, and MUST read "Saving…" while the save runs, with both buttons disabled and the dialog not dismissible by any means.
- **section-markers**: A section that holds unsaved changes MUST carry a dot in the list, and one that holds an error a red dot, each with an accessible name ("unsaved changes", "has an error").
- **validate-before-save**: Save MUST first check the draft: a reserved slug (`isReservedSiteSlug`) MUST show "This slug is reserved. Choose another." under the slug field, and a changed layout MUST be checked with `validateManagedSiteDocument`, listing "The layout can't be saved yet:" with `<Element name> (<id>): <message>` per fault and "There are more problems than these." when truncated. Either MUST send nothing, mark its section red and show that section. While the layout check runs Save MUST read "Checking…".
- **save**: Save MUST call `update` with the patch once. On success it MUST close the dialog and navigate to the saved site's slug (`[<new slug>]` when the slug changed), and the frame MUST show the saved values.
- **save-errors**: A failed save MUST keep the dialog open with the draft intact and show the error once, above the footer. An update refused with code `slug_taken` MUST show "Another site already uses this slug. Choose another." under the slug field and `slug_reserved` "This slug is reserved. Choose another.", marking the field invalid and General red.
- **dirty-guard**: While the draft has changes, every way out (Cancel, ×, Escape, the backdrop, a rail selection, browser Back) MUST raise the shared "Discard unsaved changes?" alert with Discard and Stay, Stay focused; Discard closes the dialog and drops the draft, Stay returns to it. The dialog MUST register a rail exit guard (`useRailExitGuard`) while dirty. A pristine dialog closes at once.
- **general-section**: General MUST hold Title (input), Slug (input prefixed by `agenticdeveloperhub.com/<site's address.ecosystem>/sites/`, falling back to `siteHandle`, then `…`, with the hint "Changing the slug changes the address. The old one stops working."), Description (two-row textarea) and Theme (radio group of "FishLamp · dark", "FishLamp · light" and "Follow the visitor", the last with "Dark or light, whichever the visitor's device asks for.").
- **access-section**: Access MUST hold `SiteVisibilityField` bound to the draft's visibility.
- **lifespan-section**: Lifespan MUST hold `SiteLifespanFields`, fed the draft's timers as a wire lifespan (a timer that is off as `null`) and writing back the on/off and the span, so a span turned off stays in the draft.
- **layout-section**: Layout MUST hold `SiteArranger` over the draft's document, with the sample data of the site's template. It is the former layout page, and its edits wait for Save like every other section.
- **danger-zone**: The Danger zone MUST offer "Archive this site" with "It stops serving and refuses data. You can activate it again for <N day(s)>." and an "Archive…" button (disabled when the site is already archived or a `setState` call is pending), and "Delete this site" with "Removes the page, its data, its logs and its files now. This cannot be undone." and a "Delete…" button. Archive… MUST confirm, then call `setState(archived)` at once and, on success, close the dialog without the guard and navigate to the list; a failure MUST show in the confirm. Delete… MUST use `DeleteEntitySection`'s typed confirmation, call `remove`, show a failure in the confirm, and on success close the dialog and navigate to the list. Neither is part of the draft or waits for Save.

### The Data topic

- **data-reads**: `SiteDataPane` MUST read the site's data documents and log streams through the manager target with `fetchSiteData` and `fetchSiteLogStreams`, cached under the site's own query key (`adhSitesKeys.site(...)` plus `"data"` or `"logs"`), so a Sites write that touches them refreshes them, and a delete or slug rename, which removes the old slug's site key, drops them by prefix.
- **data-table**: Under the frame the pane MUST draw one full-pane table (accessible name "Data") of the documents, then the log streams, one row each, selectable: Key (mono; a log stream reads `log: <stream>`), Type (the document's format, or `<lastSeq> line(s)` for a log stream), Size (`formatBytes`) and Last updated (`agoText`). Rows MUST carry no buttons.
- **data-foot**: Under the table the pane MUST read "<n> keys and logs · <total size> of <the site's data limit>", as "7 keys and logs · 39 KB of 1 MB".
- **data-bar**: The Data topic's bar MUST hold View, "Copy push command" and Clear…, in that order, which act on the selected row and are disabled while no row is selected. For a data key, View MUST open a dialog titled with the key that shows the value as pretty-printed JSON text in a `pre`, never as HTML; a value that cannot be serialised MUST show as its string form. For a log stream, View MUST open a dialog titled `log: <stream>` that reads the stream's newest lines with `fetchSiteLogLines` (the backend's default 500) and shows them oldest first as plain text in a `pre`, never as HTML, with "No lines yet." when there are none. "Copy push command" MUST copy the `adh sites data put` command for that key (`adh sites log append` for a log stream) from the push commands (**push-parts**), and MUST be disabled, with the tooltip "The page does not read this key", when **push-parts** has no entry for the row's key or stream. Clear… MUST be disabled for a log stream, which the backend cannot clear, and on a site that is not active, with the tooltip "Activate the site to clear its data".
- **data-clear**: Clear… MUST open a destructive confirm titled `Clear <key>?` saying "Removes this data key from the site. The page shows it as empty until data is pushed again.", call `clearData` on confirm, close on success, show a failure in the confirm, and clear the error on Cancel.
- **data-states**: The table MUST show the pane's loading skeleton while its read is pending, the shared empty state with "Try again" when the read fails, and "No data yet" with "Nothing has been pushed to this site." when it succeeded empty.

### The Files topic

- **files-read**: `SiteFilesPane` MUST read the site's files with `useManagedSiteFiles`.
- **files-table**: Under the frame the pane MUST draw one full-pane table (accessible name "Files"), rows selectable: File (a thumbnail, the image itself for an image and a document icon otherwise; the last segment of the path, with the path beneath in mono), Size (`formatBytes`) and Uploaded (`agoText`). Rows MUST carry no buttons.
- **files-foot**: Under the table the pane MUST read "<n> file(s) · <size> of <the site's storage limit> · Drop files anywhere on this pane to upload them" on an active site; on a site that is not active the last clause MUST read "Activate the site to add files".
- **files-bar**: The Files topic's bar MUST hold Upload…, "Copy reference", Open and Delete…, in that order. Upload… MUST open a multi-file chooser (accessible name "Choose files") that accepts `SITE_FILE_ACCEPT`, and MUST be disabled on a site that is not active. "Copy reference", Open and Delete… act on the selected row and are disabled while none is selected: "Copy reference" MUST copy the path, Open MUST open the file in a new tab, and Delete… MUST confirm (**files-delete**).
- **files-drop**: On an active site, files dropped anywhere on the pane MUST upload as if chosen with Upload….
- **files-accept**: `siteFileProblem` MUST refuse a file over 25 MB with "<name> is over 25 MB." before looking at its type, then a file that is not an image, a PDF, text, or named `.md`, `.csv` or `.json` with "<name> isn't an image, PDF or text file.". A refused file MUST become an error row at once and never be uploaded.
- **files-content-type**: `siteFileContentType` MUST answer the browser's own type when the accept rules take it on its own (an image, text or PDF type), otherwise the type the file's extension stands for: `.md` `text/markdown`, `.csv` `text/csv`, `.json` `application/json`, matched without regard to case; for a file the rules refuse it MUST answer `undefined`.
- **files-upload**: Each accepted file MUST upload through `uploadFile`, passing `siteFileContentType(file)` as `contentType` so a file accepted by its name is not stored untyped, with a row at the top of the table showing a progress bar (accessible name `Uploading <name>`); while it is selected, Delete… reads Cancel upload and aborts it. An aborted upload's row MUST be dropped. Leaving the pane MUST abort every upload still running.
- **files-refusals**: A failed upload MUST keep an error row, selectable, that the bar's Delete… dismisses, reading for the refusal code: `file_too_large` "<name> is larger than a site allows for one file."; `quota_exceeded` "<name> would put this site over its storage limit."; `too_many_files` "This site already holds as many files as it can."; `site_not_active` "The site isn't active. Activate it to add files."; `invalid_file_path` "<name> has a name a site can't use. Rename it and try again."; otherwise the error's message, or "Couldn't upload <name>.".
- **files-delete**: Delete… MUST open a destructive confirm titled `Delete <name>?` saying "Removes the file from the site. A page that shows or links to it shows nothing there.", call `deleteFile` on confirm, close on success, show a failure in the confirm, and reset on Cancel. Delete MUST work in any state of the site.
- **files-states**: The table MUST show the pane's loading skeleton while the read is pending, the shared empty state with "Try again" when it fails, and "No files yet" with "Upload images and documents the page can show or link to." when it is empty.

### The shared access fields

- **visibility-field**: `SiteVisibilityField` MUST be a radio group (accessible name "Access") of Ecosystem ("Only members of this ecosystem can open it."), Hub ("Anyone signed in to the hub can open it.") and Public ("Anyone on the internet can open it. No sign-in."), reporting the chosen visibility.
- **lifespan-fields**: `SiteLifespanFields` MUST hold a switch (accessible name "Make inactive after a time") and span select for "Make inactive after"; a nested switch for "Restart the timer whenever data is pushed" that is disabled while the inactivity timer is off; a switch ("Archive after a time inactive") and span select for "Archive after", followed by "inactive"; and the line "Archived sites are deleted after <N day(s)>. That is set for every site at once, under Archived.", with `…` until the ecosystem's Sites settings load. A span select MUST be disabled while its switch is off.
- **lifespan-kept-span**: A timer switched off MUST report `null` and keep showing its span; switched on again it MUST report the span it kept (1440 minutes when it opened off).
- **span-options**: A span select (`w-32`) MUST offer 1 hour, 6 hours, 24 hours, 3 days, 7 days and 30 days, plus the span that timer opened with, in order, when it is none of those, plus the current value when it is still missing, each named by `spanLabel`.

### The slug rules

- **slug-pattern**: A slug MUST match `^[a-z0-9](?:[a-z0-9-]{0,62}[a-z0-9])?$`: 1 to 64 lower-case letters, digits and hyphens, starting and ending with a letter or digit (`SITE_SLUG_PATTERN`, `SITE_SLUG_MAX`).
- **slug-reserved**: The slugs `settings`, `catalog`, `validate`, `address`, `new` and `archived` MUST be reserved (`RESERVED_SITE_SLUG_SET`, in `site-slug.ts`; `address` is the route of the ecosystem's address handle). The set MUST be built by spreading `RESERVED_SITE_SLUGS` from `sites-path.ts` and adding `settings`, `catalog`, `validate` and `address`, never by restating the grammar's own segments.
- **slug-from-title**: `siteSlugFromTitle(title)` MUST lower-case the title, turn each run of characters outside `[a-z0-9]` into one hyphen, trim hyphens from both ends, cut to 64 characters and strip a hyphen left at the cut, and give `site` when nothing is left. It MUST drop accented and non-Latin letters rather than fold them, as the backend does.
- **slug-unique**: A slug MUST be unique within its ecosystem, not across a workspace's ecosystems: the address names the ecosystem, so another ecosystem's site never takes a slug. The wizard checks only the slugs it has read (**taken-slugs**), and the backend's `slug_taken` catches the rest.
- **slug-problem**: `siteSlugProblem(slug, taken)` MUST give, checking in this order, "Use lower-case letters, digits and hyphens." for a slug the pattern refuses, "That address is reserved." for a reserved slug, "A site already uses that address." for a slug in `taken`, and `null` otherwise.

### The new site wizard

- **wizard-dialog**: `NewSiteWizard` MUST be built to the multi-step-dialog block recipe: one modal, 960 by 736 CSS pixels capped to the window, the same on every step from Starting point to Done; a step with more content than room MUST scroll up and down inside the dialog's body, and nothing in it MUST make the dialog scroll sideways. On a phone the dialog MUST be a sheet.
- **wizard-steps**: The step track MUST list Starting point, Name, Arrange, Access and lifespan, and Done, numbered in order, with Arrange listed only while Custom is chosen: choosing a template MUST remove it from the track and its numbering, and choosing Custom again MUST restore it. A finished step MUST show a check in place of its number. The track MUST fit on one line. Each step MUST open with its line: Starting point "Pick what the page starts as. You can change the layout later in Settings."; Name "What the site is called and where it lives."; Arrange "Drag elements into the page and set what each one reads."; Access and lifespan its Access and Lifespan sections.
- **wizard-footer**: Every step MUST use one footer: Back at the left, hidden on Starting point with its place kept; Cancel then the step's action at the right. The action MUST read Next on every step before the last, and "Create site" on Access and lifespan.
- **wizard-initial-template**: Given an `initialTemplateKey` the catalog knows, the wizard MUST open on Name with that template chosen; an unknown key MUST be ignored and the wizard open on Starting point.
- **wizard-start**: The Starting point step MUST show `SiteTemplateGallery`, and Next MUST be disabled until a choice is made.
- **wizard-slug**: On Name, the slug MUST follow `siteSlugFromTitle(title)` until the slug field is edited by hand, and then keep what was typed. Its hint MUST read "Lower-case letters, numbers and dashes. This is the address, and the name you push data to.". Its problem MUST be `siteSlugProblem` against the taken slugs, or "A site already uses that address." for a slug the server has refused as taken.
- **wizard-address**: The slug field MUST be prefixed by `<host>/<siteHandle>/sites/`, from the page's own origin read on the client, where `siteHandle` is the ecosystem's handle, never the workspace slug, and reads `…` while it is undefined. A bad slug MUST show its problem as an error and mark the field invalid.
- **wizard-name-next**: Next on Name MUST be disabled while the title is blank or the slug has a problem, and MUST go to Arrange for Custom and to Access and lifespan for a template. The description is optional and MUST be labelled "(optional)".
- **wizard-arrange**: The Arrange step MUST show `SiteArranger` over a document that starts empty. Next MUST be disabled while the page has no element or a check is running, reading "Checking…" while it runs. Next MUST check the document with `validateManagedSiteDocument`: a valid document MUST go to Access and lifespan; an invalid one MUST stay and list, above the footer, "The page can't be saved yet:" with each fault named `<Element name> (<id>)` (or "Page" when its pointer names no element) and its message, plus "More problems were found than are listed." when truncated. A failed check MUST show its message, or "Couldn't check the layout.", above the footer.
- **wizard-access**: The Access and lifespan step MUST hold `SiteVisibilityField` and `SiteLifespanFields`, starting at Ecosystem with a 24-hour inactivity timer that restarts on push and a 24-hour archive timer.
- **wizard-back**: Back MUST go to the previous listed step with every choice intact.
- **wizard-create**: "Create site" MUST call `create` with the trimmed title, the slug, the visibility, the lifespan, the trimmed description only when it is not blank, and either the arranged `document` (Custom) or the `templateKey` (a template), never both. While it is pending both footer buttons MUST be disabled, the action MUST read "Creating…", and the dialog MUST NOT be dismissible.
- **wizard-create-refused**: A failed create MUST keep the dialog on Access and lifespan with every choice intact and show its error once, above the footer. A create refused with code `slug_taken` MUST read "The site was not created: the slug <slug> was taken a moment ago. Go back to Name and choose another." and mark that slug taken, so Name shows it as the slug's problem. Any other failure MUST show its message.
- **wizard-done**: Done MUST be titled "Site created" and read "<title> is live and waiting for data.", then show code snippets labelled "Site address" (`createdSiteUrl`: the origin plus the created site's `address.path`, as the backend answered it; `/<siteHandle>/sites/<slug>` only when the answer carries none; and no snippet at all when the answer carries none and `siteHandle` is not known), "Set a value" (`sitePushCommands`'s `dataPut`) and, only when it is not null, "Append a log line" (`logAppend`), each wrapping its long lines inside its own box (`CodeSnippet` with `wrap`) and copying the whole command exactly; the line "A model connected through MCP can do the same with its sites tools."; and a lifespan line: "It stays active until you make it inactive." with no inactivity timer, "It goes inactive <span> after the last push" when it restarts on push and "It goes inactive <span> after it was created" otherwise, followed by ", and is archived <span> after that." when the archive timer is on, else ".". Its footer MUST hold Close and the primary "Open site", with no Back, no Cancel and no Settings button; Open site MUST call `onCreated` and then navigate to the new site, which selects it in the rail; Close does the same, as **wizard-close** says.
- **wizard-close**: Closing after the site was created MUST NOT ask, and Close, ×, Escape and the backdrop MUST each call `onCreated` and open the new site, navigating to `[<slug>]` so it is selected in the rail (multi-step-dialog `create-in-modal`). Before that, closing (Cancel, ×, Escape, the backdrop, browser Back, or a rail selection or breadcrumb, caught by a rail exit guard registered with `useRailExitGuard` while anything is entered) with anything entered (a title, a description, a slug edited by hand, a template chosen, or an element placed) MUST raise the unsaved-changes alert "Discard unsaved changes?" with "The new site has not been created.", Discard and Stay, Stay focused; Discard calls `onClose`. With nothing entered it MUST call `onClose` at once.

### The template gallery

- **gallery-choices**: `SiteTemplateGallery` MUST be a radio group (accessible name "Starting point") with one tile per catalog template, then a Custom tile (key `custom`), laid out in one, two or three columns by width.
- **gallery-thumbnail**: Each template tile MUST show its name and a thumbnail that is a real `SiteRenderer` render of the template's document and sample data, with the template's `sampleSite` as `site` so its title and subtitle draw the demo heading, laid out 640px wide and scaled to 0.4, inert and hidden from assistive technology. The Custom tile MUST show a dashed "+" in its place.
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
- **push-parts**: `sitePartCommands({ ecosystemId, slug, document })` MUST return one entry per part of the page that reads data, in page order: each data-bound element at the top of its key, and each log-stream element. An entry MUST carry the part's name and line, named for what a visitor sees (from the element's catalog entry: a `markdown` element is "Page text", "the body of the page, written in Markdown"; a link list "Links"; a file link "Attached file"), never the element's type name; its key (or log stream); and its commands, built as **push-data**, **push-markdown** and **push-log** build theirs, with the same quoting, for that part's key alone. A part that shows a file MUST list `adh sites files upload -E <ecosystemId> <slug> ./<file name>` before its `data put`. The Data topic's "Copy push command" and the waiting states MUST read their commands from it; `dataPut` and `logAppend` MUST stay equal to the first data part's and first log part's commands.

### Waiting states

- **manager-unfed**: When a manager's site is unfed, as LiveSite's `unfed` slot decides it ([adhsdk.ingredient.site-renderer](cookbook:0f0539e6-bc57-4eab-a3ff-ce3e8b35bdaf) `live-unfed-slot`: the page has at least one part that reads data and nothing at all has been pushed), the page body MUST be replaced by one panel, given as that slot: the heading "This site has no data yet", the line "The page is live, and it is empty because nothing has been sent to it. It has <n> parts. Run a command below, or have a model send the same thing, and that part appears here at once." (`one part` when there is one), then one block per part from `sitePartCommands` (**push-parts**), in page order, then "A model connected through MCP sends the same data with its sites tools. The API button above shows the HTTP calls." and "Listening. This page redraws by itself the moment the first value arrives.". The panel MUST clear by itself when the first value arrives.
- **part-block**: Each part's block MUST show the part's name (what a visitor sees: "Page text", "Links", "Attached file"), its line ("the body of the page, written in Markdown"), "no data yet", and its commands as one copyable `CodeSnippet` with a Copy button. It MUST NOT print an element's type name ("Markdown", "Link list", "File link") or the words "waiting for data" (empty-state `no-internal-names`).
- **manager-partly-fed**: Once some data has arrived, each part still empty MUST draw, in its own place on the page, "<Part name> has no data yet." with its commands, for a manager only.
- **visitor-unfed**: A visitor MUST never see a command, a key name or a hole. When the site is unfed (the same `live-unfed-slot` decision as **manager-unfed**), the visitor's page MUST show one empty state, given as LiveSite's `unfed` slot, "Nothing has been published here yet" with "This page is set up but has not been sent anything to show. It fills in by itself when something arrives, so you can leave it open."; once some data has arrived, a part with no data MUST NOT be drawn.
- **no-page**: A site whose document has no element MUST show, for a manager, "This site has no page yet" with "Its layout is empty, so there is nothing to draw. Add elements in Settings, under Layout." and a "Settings…" button that opens the dialog on Layout; for a visitor, the visitor-unfed state. No-page MUST be decided before the unfed states: a site with no element never shows the **manager-unfed** panel, and a page whose elements read no data draws as it is.

## Appearance

- **Corner radius**: Dialogs and confirms the `@adh-sdk/ui` components' own; part blocks and the inactive notice `rounded-lg`; code spans `rounded`.
- **Padding**: Every pane `p-6`; part blocks `p-4`; theme choices `p-2.5`.
- **Font**: The title row's title as the detail header draws it; section headings in the settings dialog `text-sm font-semibold`; the summary line, table feet and captions `text-xs`; slugs, data keys, file paths and stream names in the mono face.
- **Background**: Code spans and the JSON viewer `bg-apt-surface-2`; the inactive notice the warning callout's.
- **Foreground/Text**: Primary text `text-apt-text`, secondary `text-apt-text-muted`, tertiary `text-apt-text-dim`; the summary line's lifespan in its tone, as in **tone-colours**; the Deletes column and the Danger zone heading `text-apt-red`; the state icon green for active and orange for inactive.
- **Border**: The Danger zone `border-apt-red/40`, under a divider; the chosen theme option `border-apt-gold`; a field `border-apt-red` while it carries an error.
- **Shadow**: None of its own; dialogs and menus use the `@adh-sdk/ui` components' own.
- **Min/Max size**: The settings dialog and the wizard take their size and narrow-window behaviour from their block recipes (settings-dialog `one-fixed-size`, and **wizard-dialog** for the wizard); the wizard's step track fits on one line. Tables fill the pane. The span select `w-32`; the days input `w-20`; the JSON viewer `max-h-[60vh]`. The arranger's columns are `minmax(0, 13rem)`, `minmax(0, 1fr)` and `minmax(0, 17rem)` from `md`; a gallery thumbnail frame is `h-28`.

All colours are the family's `apt-*` tokens; the feature sets no raw colour. Badges, buttons, menus, dialogs, tables, switches, radio groups, inputs, selects, the callout, the select hint and the empty state are the `@adh-sdk/ui` components.
## States

| State | Appearance change |
|-------|------------------|
| Default | The select hint, the archived detail, the wizard, a site's Page, Data or Files topic, or the settings dialog over the page, as the path names |
| Pressed | Delegated to the `@adh-sdk/ui` buttons and menu items |
| Disabled | The list's + for a member, with the managers-only tooltip; the bar's Deactivate or Activate and Extend while a write is pending; Data's View, Copy push command and Clear…, Files' Copy reference, Open and Delete…, and Archived's Activate and Delete… while no row is selected; Clear… on a log stream or a site that is not active; Upload… on a site that is not active; settings Save while the draft is unchanged, and both footer buttons while saving; wizard Next until its step is complete and while a check runs; wizard buttons while creating; refused palette chips; the retention Save outside 1 to 90 days |
| Focused | Delegated to the `@adh-sdk/ui` components |
| Loading | "Loading sites…" with "Reading this workspace's sites." and a skeleton in the detail panel; the rail's empty label "Loading…"; the frame drawn from the row while a site's own read runs, with only the page body waiting; a section's loading state in the settings dialog for a field the row does not carry; the Data and Files tables' skeletons; the rail level shows busy while fetching; "Checking…" while a layout is validated; "Creating…" and "Saving…" while a write runs; a progress bar per upload |
| Empty | "No sites yet" with one "New site" action; "No archived sites"; "No data yet" and "No files yet" in their topics; "This site has no data yet" with each part's commands (manager) or "Nothing has been published here yet" (visitor); "This site has no page yet"; "Nothing to see here" in the visitor list; an empty arranger page with its drop zone |
| Error | The shared empty state with what happened and "Try again" for a failed scope, list, site, Data or Files read; a failed refetch inline over a still-drawn site; a write error under the summary line; a save error above the settings footer, with the failing section's red dot; field errors beside their fields; destructive-act errors inside their confirms; layout faults in the Layout section and on Arrange; an upload's error row; a JSON field's parse error |
| Missing | "This site doesn't exist" with "There is no site at /<slug> in this workspace. It may have been deleted, or the address may be mistyped." and Back to Sites; for a visitor, "This site is not available" (with Sign in when signed out), the same as a site the visitor may not see |
| Inactive site | The bar offers Activate and no Extend; the notice under the summary line; Clear… and Upload… disabled |
## Accessibility

- Tables carry accessible names: "Archived sites", "Data", "Files".
- Every bar button carries a visible label; every icon-only control has an accessible name ("Copy address", `Copy <command>`); every decorative icon is `aria-hidden`. The rail's state icon is named "Active" or "Inactive", and tells the state by shape as well as colour.
- Disabled buttons whose reason matters carry their tooltip on a wrapping element, because a disabled button receives no pointer events.
- The Extend menu's trigger is a labelled button; its items name the timer they act on.
- The settings dialog's section list is a list of buttons, the chosen one with `aria-current`; a section's dot is named "unsaved changes" or "has an error". Fields are labelled: inputs through `Label htmlFor`, the radio groups by `aria-label` ("Theme", "Access", "Starting point"), each switch and span select by its own `aria-label`; a refused field sets `aria-invalid` and `aria-describedby` to its error.
- The arranger's columns are sections named "Elements", "Page" and "Settings"; each row's name button reports its selection with `aria-pressed`; drag has a keyboard path in Move up, Move down and the palette's click-to-add; each prop's data key input is named `<label> data key`; a required prop's * is hidden and "(required)" read instead.
- The gallery's tiles are radio items; each thumbnail is `inert` and `aria-hidden`, so the tile reads as its name.
- Each upload row names its progress bar `Uploading <name>`; Upload…'s chooser is named "Choose files"; dropping on the Files pane is never the only way to add a file.
- Destructive acts go through `AlertModal` confirms; leaving a changed settings dialog or wizard goes through `UnsavedChangesAlert`, with Stay focused.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. Whether the state icon's green and orange, the summary line's lifespan tones and the `text-apt-text-dim` captions meet WCAG AA contrast in both themes cannot be read from the source; a measurement of the resolved token values in the light and dark themes would settle it.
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
| adh-sites-014 | bar-state, button-bar | manager opens an active site; then an inactive one | the bar reads Deactivate, Extend, Open in new tab, Settings…; then Activate, Open in new tab, Settings… with no Extend; Deactivate calls `setState({ slug, state: "inactive" })` with no confirm |
| adh-sites-015 | level-rows, member-topics | member opens the rail with two sites and chooses one | rows carry the title and a state icon, no subtitle; no child level opens; the page has no bar and no summary line |
| adh-sites-016 | summary-line, summary-lifespan | an active Run monitor site, visibility Ecosystem, inactivity timer due in 3 days, last push 2 min ago | the summary line reads Active · Ecosystem · Goes inactive in 3 days · Run monitor · Last data 2 min ago · the address with "Copy address"; none of it is a control |
| adh-sites-017 | archived-view, archived-columns, archived-foot | manager at `["archived"]` with two archived sites, retention 30 days | title "Archived", a bar, a selectable table with Site, Template, Archived and Deletes and no row buttons; foot "2 archived sites · They do not serve and refuse data · Each is deleted 30 days after it was archived" |
| adh-sites-018 | archived-delete-confirm | select one archived row, Delete…; then select two, Delete… | `Permanently delete <site name>?`, then `Permanently delete 2 sites?`; `remove` called for each only after "Permanently delete" |
| adh-sites-019 | danger-zone | settings dialog, Danger zone, Archive…, confirm; the call succeeds | `setState({ slug, state: "archived" })` at once, without Save; the dialog closes with no unsaved-changes alert and the list opens |
| adh-sites-020 | extend-control | active site with an inactivity timer; inactive site | Extend with "Restart the … timer" and "Never go inactive"; no Extend |
| adh-sites-021 | inactive-notice | an inactive site; an active site | the notice "This site is inactive. Visitors see "not available" …" under the summary line, with no button; nothing there |
| adh-sites-022 | managed-errors | Deactivate fails | its message shows under the summary line |
| adh-sites-023 | member-view | member opens a site | title and visitor `LiveSite`, no controls |
| adh-sites-024 | save, patch-only-changes, settings-footer | settings dialog: change only the title, Save | Save enabled once changed; `update` called once with `{ title }` only; the dialog closes and the title row shows the new title |
| adh-sites-025 | save-errors | Save refused with code `slug_taken` | the dialog stays open with the draft; "Another site already uses this slug. Choose another." under the slug field; General carries a red dot |
| adh-sites-026 | data-bar, data-clear | Data topic of an inactive site, a key selected; of an active site, Clear… then confirm | Clear… disabled with "Activate the site to clear its data"; `clearData({ slug, key })` |
| adh-sites-027 | settings-manager-only | member at `[slug, "settings"]` | the member view of the site, no dialog |
| adh-sites-028 | reserved-slugs | `RESERVED_SITE_SLUGS`; `isReservedSiteSlug` of `"archived"`, `"new"`, `"settings"`, `"release-train"` | `["archived", "new"]`; `true`, `true`, `false`, `false` (sites-path.test.ts "reserved slugs") |
| adh-sites-029 | validate-before-save, section-markers | settings dialog: change the slug to `archived`, Save | "This slug is reserved. Choose another." under the slug field; General carries a red dot and shows; `update` not called |
| adh-sites-030 | next-sweep-step | schedule with `deletesAt` and `archivesAt` set; with only `inactivatesAt`; with none | `{ act: "delete", at: deletesAt }`; `{ act: "inactivate", at: inactivatesAt }`; `null` (site-time.test.ts "nextSweepStep") |
| adh-sites-031 | managed-errors | managed view with the site cached, then a refetch fails with a 500 | the frame and `LiveSite` stay; the error shows inline above the page |
| adh-sites-032 | archived-error | manager at `["archived"]`; Activate on a selected row fails | the message shows in the pane's write-error line above the table |
| adh-sites-033 | form-seed | settings dialog open and unchanged; a refetch brings another manager's title change | the draft stays clean and Save disabled; Save after another edit sends only that edit |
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
| adh-sites-046 | new-view, wizard-start | a manager at `["new"]`; a member at `["new"]` | the wizard over the select hint, on Starting point; the select hint only |
| adh-sites-047 | wizard-initial-template | a manager at `["new", "progress"]` | the wizard opens on Name with Progress chosen |
| adh-sites-048 | level-selection, settings-dialog | `[slug, "layout"]` | the Page topic with the settings dialog open on Layout; the slug selected in the rail |
| adh-sites-049 | level-new | + in the list toolbar for a manager; for a member | navigates to `["new"]`; disabled with "Only people who manage this workspace's sites can create one" |
| adh-sites-050 | wizard-name-next, wizard-access, wizard-create, wizard-done | a template walked through Name and Access, then Create | Arrange skipped; `create` sent `templateKey` and no `document`; Done shows the snippets (NewSiteWizard.test.tsx) |
| adh-sites-051 | wizard-arrange, wizard-create | Custom: an element placed, the check passes, Create | `validateManagedSiteDocument` called; `create` sent `document` and no `templateKey` |
| adh-sites-052 | wizard-arrange | Custom with a check that returns faults | stays on Arrange and names the element at fault |
| adh-sites-053 | wizard-slug, wizard-name-next | a title whose slug is taken | Next disabled |
| adh-sites-054 | wizard-create-refused | `create` refused 409 `slug_taken` | stays on Access and lifespan with "The site was not created: the slug <slug> was taken a moment ago. Go back to Name and choose another."; Back to Name shows "A site already uses that address." |
| adh-sites-055 | wizard-close | a title typed, then close; then the same with browser Back; then, after Create, press Escape | the unsaved-changes alert opens; it opens again for Back; after Create no alert opens and the new site is selected in the rail |
| adh-sites-056 | palette, arranger-selection | a palette click; with a container selected | a row added and the document reported; the element added inside the container (SiteArranger.test.tsx) |
| adh-sites-057 | page-reorder, arranger-selection | Move down; Remove on the selected row | the order reported swapped; the row and its selection gone |
| adh-sites-058 | prop-data-key | type a prop, type a data key, clear the key | the literal written; `{ "$data": "/<key>" }` written; the literal written back |
| adh-sites-059 | prop-json | invalid then valid JSON in a JSON field | only the valid value is reported |
| adh-sites-060 | layout-section, patch-only-changes | settings dialog, Layout: move an element, Save, the check passes | `update` called with `{ document }` only, no `templateKey` |
| adh-sites-061 | validate-before-save | Save with a layout check that returns faults | "The layout can't be saved yet:" with each fault; Layout carries a red dot; no `update` |
| adh-sites-062 | dirty-guard | settings dialog with a layout edit; Cancel; Stay; Escape; Discard | the alert opens; the draft is kept; the alert opens again; the dialog closes with no request |
| adh-sites-063 | settings-manager-only | a member at `[slug, "layout"]` | the member view of the site, no dialog |
| adh-sites-064 | open-settings | Settings… in the bar | navigates to `[slug, "settings"]`; the dialog opens on General over the page |
| adh-sites-065 | files-table, files-bar, files-states | Files topic with an image and a PDF; an empty list; a row selected, Copy reference | File, Size and Uploaded with an image thumbnail; "No files yet" with "Upload images and documents the page can show or link to."; the path copied |
| adh-sites-066 | files-foot, files-drop, files-accept | an inactive site; an active site with a refused file dropped on the pane | the foot ends "Activate the site to add files" and Upload… is disabled; an error row and no `uploadFile` |
| adh-sites-067 | files-upload, files-refusals | an accepted file; a refusal `quota_exceeded` | `uploadFile` with a progress row; "<name> would put this site over its storage limit." |
| adh-sites-068 | files-delete | select a file, Delete…, then confirm | `deleteFile({ slug, fileId })` only after the confirm |
| adh-sites-069 | list-empty, list-create-buttons | a manager with no sites; a member with none | "No sites yet" with one "New site" action and no starters; that action disabled for the member |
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
| adh-sites-085 | general-section | settings dialog for a site whose `address.ecosystem` is `narratives` | the slug prefix reads `agenticdeveloperhub.com/narratives/sites/` |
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
| adh-sites-101 | select-hint | a manager with two sites at `[]`; a member | "Select a site to view or edit it here." with its line, and no table or counts; "Select a site to view it here." with "These are the sites this workspace shares with you." |
| adh-sites-102 | site-topics, topic-titles, topic-frame | a manager chooses "Narratives run" | a child level Page, Data, Files with Page selected; the title "Page (Narratives run)" over the bar and the summary line |
| adh-sites-103 | parse-data, parse-files, path-of | `["narratives-run", "data"]`; `["narratives-run", "files"]` | `{ kind: "data", slug }`; `{ kind: "files", slug }`; each round-trips |
| adh-sites-104 | view-title-row | a manager opens a site | the title row holds the title, the actions slot, API and help, and no state, visibility, lifespan, Settings or Close control |
| adh-sites-105 | frame-from-row, settings-draws-at-once | choose a site whose own read is pending; open Settings… while it still is | title row, bar and summary line draw from the list row; the dialog draws seeded from the row with Layout loading |
| adh-sites-106 | settings-sections, settings-header, settings-footer | open the settings dialog | "Site settings" with the site name; General, Access, Lifespan, Layout, then Danger zone under a divider; Cancel then Save, Save disabled |
| adh-sites-107 | archived-row | a manager with no archived sites; a manager with live sites; a member | "Archived (0)" as the only extra row; it ends the level under a divider; no Archived row |
| adh-sites-108 | archived-empty | a manager at `["archived"]` with none archived | "No archived sites" with its line; Activate and Delete… disabled |
| adh-sites-109 | archived-delete-after-edit | Delete after: 30 days…, type 120; type 14, Save | Save disabled; `saveSettings({ archivedDeleteAfterDays: 14 })` and the dialog closes |
| adh-sites-110 | data-table, data-foot | two data documents and one log stream with 12 lines | three selectable rows, the stream as `log: <stream>` with "12 lines"; the foot "3 keys and logs · <size> of <limit>" |
| adh-sites-111 | push-parts | a page with a markdown element bound to `/body` and a log stream `main` | two parts in page order: "Page text" ("the body of the page, written in Markdown") with its `data put`, and the log with its `log append`; no element type name |
| adh-sites-112 | manager-unfed, part-block | a manager opens a site with a page and nothing pushed | "This site has no data yet", one block per part with "no data yet" and a Copy button; never "waiting for data" |
| adh-sites-113 | manager-partly-fed, visitor-unfed | one of two parts has data: as a manager; as a visitor; nothing pushed, as a visitor | "<Part name> has no data yet." with its commands in place; that part not drawn; "Nothing has been published here yet" |
| adh-sites-114 | no-page | a site whose document has no element: manager; visitor | "This site has no page yet" with "Settings…" opening the dialog on Layout; the visitor-unfed state |
| adh-sites-115 | summary-lifespan | `summaryLifespanText` for a schedule with only `deletesAt`; only `archivesAt`; only `inactivatesAt`; none | "Deleted in …" (danger); "Archived in …" (warn); "Goes inactive in …" (muted); "Never goes inactive" (dim) |
| adh-sites-116 | wizard-dialog, wizard-steps, wizard-footer | walk the wizard from Starting point to Done with a template | one size throughout; Arrange not listed; Back hidden on Starting point with its place kept; Next, then "Create site" |
| adh-sites-117 | detail-feature-off | the list read fails 404 `feature_not_enabled` | "Sites isn't turned on for this workspace" with its line and "Open Ecosystems"; the rail lists no rows |
| adh-sites-118 | data-bar, topic-frame | Data topic with a key the page reads, a key it does not and a log stream; select each and press View, then look at Copy push command | the bar holds only View, Copy push command and Clear…, with no Settings… and no summary line; the log stream's View shows its lines in a `pre`; Copy push command is disabled with "The page does not read this key" for the unread key only |
| adh-sites-119 | danger-zone | the settings dialog's Danger zone for an archived site; then for an active site while a `setState` call is pending | Archive… is disabled in both |
## Edge Cases

- A site titled with an empty string is shown by its slug everywhere a name is drawn, the topic titles included.
- A site whose `templateKey` is null or unknown to the catalog reads "Custom".
- A path whose first segment is `archived` always opens the archived detail (the select hint for a member), and one whose first segment is `new` always opens the wizard; sites with those slugs cannot be addressed, so the settings dialog refuses both as a slug before saving, the wizard refuses them, and the backend refuses them with `slug_reserved` too.
- The path grammar accepts `settings`, `layout`, `data` and `files` as slugs, since each is only ever read as a second segment. The backend still reserves `settings` (with `catalog` and `validate`): the wizard refuses it before Create, while the settings dialog lets it through and shows the backend's `slug_reserved` under the slug field.
- A member who follows a link to `["new"]` sees the select hint with no wizard; a link to `["new", <key>]` with a key the catalog does not know opens the wizard on Starting point.
- A member who follows a link to a site's `data`, `files`, `settings` or `layout` sees the site's page alone.
- The wizard's taken slugs are the ones the feature has read; a slug taken by a site created elsewhere since is caught by the backend's `slug_taken`, which keeps the wizard on Access and lifespan with the sentence that sends the reader back to Name.
- The same slug can name two sites of one workspace when they live in different ecosystems, since a slug is unique only within its ecosystem; the member's list is read by the workspace's handle, which answers the workspace's own ecosystem first, so a member's site view reads the site by its own `address.ecosystem`. With an `onMoved`, the member's rail and the visitor list show both, and the one served elsewhere opens at its own address; without one, each shows one row for the slug, the workspace's own site, since a row can open only by its slug. The visitor page at `/<owner>/sites/<slug>` shows the site the backend answers there and redirects only when that site's address is elsewhere; when the owner's own site is hidden from the reader it is not available, never the other ecosystem's twin.
- `address` cannot be a site's slug: the wizard refuses it before Create, and the settings dialog lets it through and shows the backend's `slug_reserved`.
- An old address (the workspace's handle, or a handle the ecosystem gave up) still answers a site, with the address it has now; the visitor feature reports it through `onMoved`, and so does the member feature for a site of another ecosystem the workspace owns (**member-moved**), and a host that passes none just draws the site.
- A list row from a backend older than the ecosystem address carries no `address` (or a null one): the site is taken as served where it was asked for, nothing has moved, and the member view reads it by the workspace's handle.
- A named ecosystem's handle is not known until its address read lands, so the wizard and the empty state show `…` (and the wizard no address line) rather than the workspace's slug; the workspace's own ecosystem shows the workspace slug in the meantime. When that read fails the feature says so above the pane, and a site created meanwhile whose answer carries no address shows no "Site address" snippet on Done.
- A title made only of symbols or non-Latin letters gives the slug `site`; an accented letter is dropped, so "Café" gives `caf`.
- The site address in the wizard is read from the page's origin on the client, so a server render shows no host.
- A template whose page has no data binding gives `<key>` in "Set a value"; a page with no log stream has no "Append a log line".
- The arranger reports no refused edit: a refused chip is disabled with its reason, and a drag the rules refuse leaves the page as it was.
- A site whose document cannot be read opens the Layout section with an empty page.
- A layout change saved from the settings dialog never sends `templateKey`, so a template site keeps its template name after its page is changed.
- A site chosen from the rail draws its title row, bar and summary line from the list row before its own read returns; if the read then fails with 404 (deleted elsewhere in the meantime) the frame gives way to "This site doesn't exist".
- A settings dialog opened while the site's own read is pending draws from the row; the Layout section shows its loading state until the document arrives, and Save waits for no read.
- A file the browser offers that the Files topic refuses (too big or the wrong type) never reaches the backend; a file the backend refuses keeps its row with the reason until dismissed with Delete….
- A `.md`, `.csv` or `.json` file the browser gives no type (Safari gives none for `.md`) or another one (`application/vnd.ms-excel` for a `.csv`) is accepted by its name and stored under the type its extension stands for, not `application/octet-stream`.
- Leaving the Files topic while uploads run aborts them, and each aborted upload's pending file is deleted by the data client ([adhsdk.ingredient.data.services.adh-sites.manage-client](cookbook:8d7e497a-7d39-4cff-a094-11d3950ed43a), upload-cleanup).
- Files can be deleted on an inactive site, though none can be added there.
- An archived row in the unfiltered manager list, or in a member's visitor list, is filtered out of the live list.
- A manager with no archived sites still sees the rail's "Archived (0)" row, which opens "No archived sites"; with no live sites either, that row is the rail's only row, and the detail shows "No sites yet".
- The feature-off check reads only the live list's error; a failure of the archived list or the scope is not treated as feature-off.
- A timer that is due or overdue reads `1 min`, never `0 min` or a negative time, until the sweep acts and a list read picks up the change (`useManagedSites`, `useOwnerSites` and `useManagedSite` in [adhsdk.ingredient.data.services.adh-sites.manage-client](cookbook:8d7e497a-7d39-4cff-a094-11d3950ed43a) refetch every 30 seconds and on every window focus).
- A time slightly in the future (clock skew) reads `0 s ago`.
- `stateChangedAt` or `deletesAt` null on an archived row shows `—`.
- The ecosystem's `archivedDeleteAfterDays` not yet loaded shows `…` in the Archived bar, foot and settings, `…` for the days in the Danger zone's Archive line, and disables "Delete after".
- A retention draft that is empty, fractional, below 1 or above 90 keeps the retention dialog's Save disabled. A value above 90 that the backend already holds (set from the command line, which allows up to 365) is shown as it is; the dialog only refuses to save one.
- A span set outside the standard list (from the command line or the API) is offered in its sorted place, named in minutes, hours or days by `spanLabel`.
- Renaming the slug in the settings dialog closes it and moves to the new slug's page.
- Archiving from the Danger zone closes the dialog without the unsaved-changes guard, even with other edits in the draft, because the site has left the live list; the failure of an archive shows in its confirm and leaves the dialog open.
- A background refetch of an open site that fails keeps the frame and the page on screen with the error inline; only a failed read with nothing cached replaces them with the error.
- A refetch that brings another manager's change while the settings dialog is open does not mark the draft dirty or revert that change on Save, because the dialog diffs against its seed.
- A save the backend normalises (a trimmed title, say) shows the saved value in the frame once the dialog closes.
- Two writes from the bar that fail in turn: the page shows only the most recently submitted failure.
- A data value that `JSON.stringify` cannot serialise (a cycle) or that stringifies to `undefined` shows as its string form.
- A site that is not active cannot have its data cleared, because the backend refuses data writes there.
- A manager's site whose parts are partly fed shows each empty part's commands in its own place; the same page drawn for a visitor leaves those parts out, so a visitor never sees a hole.
- A visitor's list shows only active sites: an inactive or archived site the owner list returns (to a signed-in manager of another ecosystem, say) would open on "not available", so the list does not hint that it exists.
- A visitor at a manager path (`archived`, `new`, a site's `settings`, `layout`, `data` or `files`) sees "This site is not available", the same as for a private or missing site, so the page never says whether the site exists.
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

`NewSiteWizard` also takes `initialTemplateKey`, `takenSlugs`, `onClose` and `onCreated`; `SiteArranger` takes `document`, `onChange`, `sampleData` and `className`; `SiteSettingsDialog` takes the site (by slug and as `AdhManagedSite`), the section to open on (`general` or `layout`) and `onClose`; `SiteFilesPane` takes the site by slug and as `AdhManagedSite`.

Fixed values in source: the clock period (30 seconds, `CLOCK_MS`); the standard spans (`SPAN_OPTIONS`: 60, 360, 1440, 4320, 10080, 43200 minutes); the span a timer starts at when turned on (1440 minutes, `SITE_DEFAULT_SPAN_MINUTES`); the wizard's starting lifespan (24-hour inactivity timer restarting on push, 24-hour archive timer) and visibility (Ecosystem); the Custom key (`custom`); the slug limit (64) and reserved slugs (`settings`, `catalog`, `validate`, `address`, `new`, `archived`); the file limit (25 MiB, `SITE_FILE_MAX_BYTES`) and accepted types (`SITE_FILE_ACCEPT`: `image/*,application/pdf,text/*,.md,.csv,.json`); the palette drag type (`application/x-adh-site-element`); the gallery thumbnail's layout width and scale (640px, 0.4); the Data key hint's quote limit (80 characters); the document limits, which are the catalog's rules from `@adh-sdk/site-renderer`; the theme key sent on a theme change (`SITE_THEME_KEY`, `fishlamp`); the archived-deletion bounds offered by the retention dialog (1 to 90 days, per the approved mockup; adhbackend `siteSettingsSchema` accepts 1 to 365); the settings dialog's and wizard's size (960 by 736 CSS pixels, capped to the window); the Archived row id (`@archived`); the topic ids (`page`, `data`, `files`). A host `@import`s `@adh-sdk/adh-sites/sources.css` once so Tailwind scans the package's classes.
## Deep Linking

| Platform | URL Pattern |
|----------|-------------|
| Web | `/<workspace>/sites` (the select hint, or "No sites yet") |
| Web | `/<workspace>/sites/archived` (the archived detail) |
| Web | `/<workspace>/sites/new` (the new site wizard) |
| Web | `/<workspace>/sites/new/<template>` (the wizard with a template chosen, on Name) |
| Web | `/<workspace>/sites/<slug>` (a site's Page topic) |
| Web | `/<workspace>/sites/<slug>/data` (its Data topic) |
| Web | `/<workspace>/sites/<slug>/files` (its Files topic) |
| Web | `/<workspace>/sites/<slug>/settings` (the settings dialog over its page, on General) |
| Web | `/<workspace>/sites/<slug>/layout` (the settings dialog over its page, on Layout) |

A site's public address is `/<ecosystem handle>/sites/<slug>`: the handle names the site's ecosystem, which is the workspace's own handle only for the workspace's own ecosystem. The `<workspace>` above is the workspace a member opens; a site's own address is the one the backend gives it (`address.path`). A visitor reaches the same paths under the owner's handle, an ecosystem's site handle or a workspace's handle: `/<owner>/sites` (the owner's list) and `/<owner>/sites/<slug>` (a site); a site asked for at an old address (the workspace's, or a handle the ecosystem gave up) is served with its current address, and `onMoved` hands that path to the host to replace the URL; every other path draws "This site is not available" for a visitor. The host decides which component to mount, `AdhSitesFeature` for a member and `AdhSitesVisitorFeature` otherwise.

The package owns the grammar below the prefix (`parseSitesPath`, `sitesPathOf`); the host owns the prefix and turns `navigate`'s segments into a URL. The `layout` path is kept so an old link to a site's layout still lands on it.
## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| level.title | "Sites" | Rail level title |
| level.new | "New site" | The list toolbar's + label |
| level.empty | "No sites yet" | Rail empty label and the list's empty state title |
| level.loading | "Loading…" | Rail empty label while the list loads |
| common.managers-only | "Only people who manage this workspace's sites can create one" | Tooltip on a member's disabled + and New site |
| detail.loading | "Loading sites…" / "Reading this workspace's sites." | Detail panel while the scope or list loads |
| detail.scope-error | "Couldn't load this workspace's sites" / "<what happened>" / "Try again" | Scope or list failed |
| detail.no-ecosystem | "This workspace has no ecosystem yet." | Scope none |
| detail.feature-off | "Sites isn't turned on for this workspace" | Feature guard |
| detail.feature-off-ecosystem | "Sites isn't turned on for this ecosystem" | Feature guard, scoped to a named ecosystem |
| detail.feature-off-body | "Sites is a feature of the workspace's ecosystem. Someone who manages the ecosystem can turn it on under Ecosystems, in the ecosystem's Features." / "Open Ecosystems" | Feature guard |
| hint.manager | "Select a site to view or edit it here." / "A site is a small live page that you or your models publish and feed with data. Pick one from the list, or add one with + in the list's toolbar." | Select hint, manager |
| hint.member | "Select a site to view it here." / "These are the sites this workspace shares with you." | Select hint, member |
| list.empty-body | "A site is a small live page at <address>. You pick a starting layout, then push data to it from the `adh` command line or from a model through MCP. The page updates as the data arrives." | "No sites yet" |
| topic.names | "Page", "Data", "Files" | A site's topics |
| topic.title | "<Topic> (<site name>)" | Topic pane title |
| bar.buttons | "Deactivate", "Activate", "Extend", "Open in new tab", "Settings…" | A site's button bar |
| summary.lifespan | "Goes inactive in <until>", "Archived in <until>", "Deleted in <until>", "Never goes inactive" | Summary line |
| summary.last-data | "Last data <ago>" / "No data yet" | Summary line |
| summary.copy | "Copy address" | Summary line |
| notice.inactive | "This site is inactive. Visitors see "not available" and data pushes are refused until it is activated." | Notice over an inactive site |
| archived.title | "Archived (<n>)" / "Archived" | Rail row; archived detail title |
| archived.delete-after | "Delete after: <n> day(s)…" | Archived bar |
| archived.foot | "<n> archived site(s) · They do not serve and refuse data · Each is deleted <n> day(s) after it was archived" | Archived table foot |
| archived.empty | "No archived sites" / "A site moves here when it is archived, by you or by its lifespan. It can be activated again until it is deleted." | Archived empty state |
| archived.retention | "Delete archived sites after" / "Applies to every site in this workspace." / "Between 1 and 90. Sites already archived keep the date they were given." | Retention dialog |
| archived.delete | "Permanently delete <site name>?" / "Permanently delete <n> sites?" / "Deleting a site deletes its page, data, logs and files. This cannot be undone." / "Permanently delete" | Archived delete confirm |
| delete.body | "Removes the page, its data, its logs and its files now. This cannot be undone." | Danger zone delete |
| view.missing | "This site doesn't exist" / "There is no site at /<slug> in this workspace. It may have been deleted, or the address may be mistyped." / "Back to Sites" | Missing site |
| view.error | "Couldn't load this site" / "Try again" | Site read failed |
| settings.title | "Site settings" | Settings dialog header |
| settings.sections | "General", "Access", "Lifespan", "Layout", "Danger zone" | Settings section list |
| settings.section-lines | "How the site is named and how it looks.", "Who can open the site.", "When the site goes inactive and when it is archived.", "What the page shows and in what order. Saved with the rest of the settings.", "These act at once, after a confirmation. They are not part of Save." | Each section's opening line |
| settings.markers | "unsaved changes", "has an error" | Section dots' accessible names |
| settings.footer | "Cancel", "Save", "Saving…", "Checking…" | Settings footer |
| settings.slug-taken | "Another site already uses this slug. Choose another." | Slug refusal |
| settings.slug-reserved | "This slug is reserved. Choose another." | Slug refusal |
| settings.slug-hint | "Changing the slug changes the address. The old one stops working." | General section |
| settings.layout-faults | "The layout can't be saved yet:" / "There are more problems than these." | Layout check |
| settings.archive | "Archive this site" / "It stops serving and refuses data. You can activate it again for <n> day(s)." / "Archive…" | Danger zone |
| unsaved.title | "Discard unsaved changes?" / "Discard" / "Stay" | Settings and wizard exit guard |
| data.clear-needs-active | "Activate the site to clear its data" | Clear… tooltip on a site that is not active |
| data.bar | "View", "Copy push command", "Clear…" | Data topic bar |
| data.foot | "<n> keys and logs · <size> of <limit>" | Data table foot |
| data.empty | "No data yet" / "Nothing has been pushed to this site." | Data topic |
| data.clear | "Clear <key>?" / "Removes this data key from the site. The page shows it as empty until data is pushed again." | Data clear confirm |
| files.bar | "Upload…", "Copy reference", "Open", "Delete…", "Cancel upload" | Files topic bar |
| files.foot | "<n> file(s) · <size> of <limit> · Drop files anywhere on this pane to upload them" | Files table foot, active site |
| files.needs-active | "Activate the site to add files" | Files foot on a site that is not active |
| files.empty | "No files yet" / "Upload images and documents the page can show or link to." | Files topic |
| files.delete-body | "Removes the file from the site. A page that shows or links to it shows nothing there." | File delete confirm |
| wizard.steps | "Starting point", "Name", "Arrange", "Access and lifespan", "Done" | Wizard step track |
| wizard.create | "Create site" / "Creating…" | Wizard action |
| wizard.checking | "Checking…" | Wizard Next while validating |
| wizard.faults | "The page can't be saved yet:" | Wizard Arrange faults |
| wizard.guard | "The new site has not been created." | Wizard exit guard |
| wizard.slug-taken | "The site was not created: the slug <slug> was taken a moment ago. Go back to Name and choose another." | Wizard create refused |
| wizard.done | "Site created" / "<title> is live and waiting for data." / "Close" / "Open site" | Wizard Done |
| wizard.mcp | "A model connected through MCP can do the same with its sites tools." | Wizard Done |
| waiting.manager | "This site has no data yet" / "The page is live, and it is empty because nothing has been sent to it. It has <n> parts. Run a command below, or have a model send the same thing, and that part appears here at once." / "Listening. This page redraws by itself the moment the first value arrives." | Manager waiting state |
| waiting.part | "<Part name> has no data yet." / "no data yet" | A part with no data |
| waiting.visitor | "Nothing has been published here yet" / "This page is set up but has not been sent anything to show. It fills in by itself when something arrives, so you can leave it open." | Visitor waiting state |
| waiting.no-page | "This site has no page yet" / "Its layout is empty, so there is nothing to draw. Add elements in Settings, under Layout." | A site with no element |
| visitor.empty | "Nothing to see here" / "<owner> has no public sites right now." | Visitor list with no active site |
| visitor.subtitle | "@<owner> · Sites" | Visitor list header |
| visitor.updated | "Updated <ago>" | Visitor site card |
| visitor.not-available | "This site is not available" | Visitor site gone, or a manager path |
| visitor.not-available-body | "It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with." | Visitor not available |
| visitor.sign-in | "Sign in" | Visitor not available, signed out |
| slug.pattern | "Use lower-case letters, digits and hyphens." | Slug problem |
| slug.reserved | "That address is reserved." | Slug problem |
| slug.taken | "A site already uses that address." | Slug problem |
| arranger.empty-settings | "Select an element to edit its settings." | Arranger Settings column |
| arranger.drop | "Drag an element here, or click one in the palette to add it at the end" | Arranger drop zone |
| prop.remove | "Remove element" | Prop editor |
| time.units | "s", "min", "h", "day"/"days", "ago", "no timer" | `site-time.ts` wording |

These keys describe intent, not an implemented lookup: every string is an English literal in the source, with no resource file or i18n call. Plurals are English-only (`n === 1` checks). Byte sizes use `formatBytes` from `@adh-sdk/ui`.
## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the feature adds no animation of its own; menus and dialogs are the shared components'. |
| Increase Contrast | Deferred to the theme and the `apt-*` tokens; see the open question on `token-contrast`. |
| Differentiate Without Color | The rail's state icon is a filled dot for active and a pause mark for inactive, and is named; the summary line says the state in words; lifespan text carries its words with the tone; a settings section's error dot is named, beside the field's own error text. |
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

- **SwiftUI**: Build the feature as a `NavigationSplitView` whose sidebar `List` is the Sites level (rows of a title and a state `Image`, a filled circle or a pause mark with an `.accessibilityLabel`, no subtitle, and an "Archived (N)" row after a `Divider`), with a `.toolbar` + for New site, a child column for a site's Page, Data and Files topics, and a detail that switches on a `SitesView` enum decoded from the path. Draw each topic's button bar as an `HStack` of labelled `Button`s under the title, with Extend a `Menu` and Settings… pushed right by a `Spacer`; the summary line a `Text` run of facts; the inactive notice a tinted `GroupBox`. Data, Files and Archived are `Table`s with `selection` on macOS (a `List` with selection on iOS), their acts in the bar. Present the settings dialog as a fixed-size `.sheet` holding a sidebar `List` of sections beside a `Form`, with Cancel and Save in its bottom bar and `interactiveDismissDisabled` while dirty plus an alert for the guard; the wizard as a fixed-size `.sheet` with a `NavigationStack` of steps and one bottom bar, the gallery a `LazyVGrid` of selectable tiles rendering each template with `ImageRenderer` at a fixed width, and the arranger an `HStack` of three columns (a `VStack` below the regular size class) with an `OutlineGroup` or `List` with `.onMove` for the page, `.draggable` / `.dropDestination` for palette chips. Upload files with `.fileImporter` and `.dropDestination(for: URL.self)` on the Files pane, showing a `ProgressView(value:)` per upload and cancelling its `Task`. Drive the shared clock with `TimelineView(.periodic(from:by: 30))`. Confirm destructive acts with `.confirmationDialog`.
- **Compose**: Use a `ListDetailPaneScaffold`: the list pane is the rail level (`ListItem`s with a leading state icon carrying a `contentDescription`, no supporting text, and an "Archived (N)" item after a `HorizontalDivider`), with a + in its top bar; the detail pane switches on a sealed `SitesView`. A topic's bar is a `Row` of `TextButton`s under the title with Settings… at the end, Extend a `DropdownMenu`; Data, Files and Archived are `LazyColumn` tables with a header row and selectable rows. The settings dialog is a fixed-size `Dialog` with a `Row` of a section list and the section body, Cancel and Save at its foot, and `BackHandler(enabled = dirty)` routing Back through the guard; fields are `OutlinedTextField`, `Switch`, `ExposedDropdownMenuBox` for spans and `RadioButton` rows with `Modifier.selectable` and `Role.RadioButton`. The wizard is a fixed-size `Dialog` (a `ModalBottomSheet` on a phone) with a `HorizontalPager` of steps and one footer, the gallery a `LazyVerticalGrid` of `Modifier.selectable` tiles, and the arranger's page a `LazyColumn` reordered with a drag modifier and `Modifier.dragAndDropSource` / `dragAndDropTarget` for chips. Pick files with `rememberLauncherForActivityResult(GetMultipleContents())`, with a `LinearProgressIndicator` per upload and a cancellable `Job`. Tick `now` from a `LaunchedEffect` loop with `delay(30_000)`. Confirm with `AlertDialog`.
- **React/Web**: Source is React 19 TypeScript at `packages/web/packages/features/adh-sites/src/`: `AdhSitesFeature.tsx` (entry, rail level and the topics' child level), `AdhSitesVisitorFeature.tsx` (the visitor entry: owner header, list, site bar, not available; `usePublicPrincipal` from `@adh-sdk/adh/profile`), `sites-path.ts` (grammar and `RESERVED_SITE_SLUGS`, no React), `sites-scope.tsx` (scope hook, context, `useSitesNow` clock), `site-time.ts` (wording, `nextSweepStep`, `summaryLifespanText` and `LIFESPAN_TONE_CLASS`, no React), `site-badges.tsx` (`siteTemplateName` and `siteDisplayName`), `site-settings-form.ts` (form rules, no React), `SiteVisibilityField.tsx` and `SiteLifespanFields.tsx`, `NewSiteWizard.tsx`, `SiteTemplateGallery.tsx`, `SiteArranger.tsx`, `SitePropEditor.tsx`, and the plain modules `site-slug.ts`, `site-document-edit.ts`, `site-prop-kind.ts`, `site-push-commands.ts` and `site-file-accept.ts` (`site-slug.ts` builds its reserved set on `RESERVED_SITE_SLUGS`). The redesign replaces `SitesListPane`, `ArchivedSitesCard`, `SiteHeaderControls`, `SiteStateBanner`, `SiteSettingsPane`, `SiteDataSection`, `SiteFilesSection` and `SiteLayoutPane` with the select hint and empty state from `@adh-sdk/ui`, an archived detail, `SiteViewPane` with the site's button bar and summary line, `SiteSettingsDialog` (on the shared settings-dialog block), `SiteDataPane` and `SiteFilesPane`; the wizard is built on the shared multi-step-dialog block. The arranger's drag and drop is `SortableSurface`, `SortableZone`, `SortableItem` and `DragGrip` from `@adh-sdk/ui/components/dnd`, with `ReorderControl` for the keyboard; palette chips use native HTML drag with their own data type. The wizard's address is read with `useSyncExternalStore` so the server renders none. It builds with `tsup` plus `tsc --emitDeclarationOnly`; the `development` export condition points at `src` for HMR. The rail integration uses `RailHostBoundary`, `StackLevels` (with `onNew`, `onPrefetch` and `end-with-non-record-rows`), `ToolbarPortal` and `useRailExitGuard` from `@adh-sdk/resource`, and title hoisting `useDetailTitle` from `@adh-sdk/ui/blocks/detail-title`. A disabled button's tooltip sits on a wrapping `span` because disabled buttons get no pointer events. The settings dialog holds its seed site in state beside the draft and diffs against it. Tests are Vitest with Testing Library and jsdom.
- **AppKit / UIKit**: On AppKit, an `NSSplitViewController` with a source-list `NSOutlineView` for the level (a state image per row with `setAccessibilityLabel`, no subtitle) and an `NSTableView` per Data, Files and Archived table with row selection; a topic's bar is a row of bordered `NSButton`s under the title, Extend an `NSPopUpButton` with a pull-down menu; the settings dialog a fixed-size sheet (`beginSheet`) with a source-list table on the left and Cancel and Save at its foot; confirms as `NSAlert` with `hasDestructiveAction`. On UIKit, a `UISplitViewController` with `UICollectionView` list layouts, a `UIMenu` on a `UIButton` for Extend, and a form-sheet `UINavigationController` for settings and the wizard. Tick the clock with a `Timer` every 30 seconds, invalidated when the view goes away. The arranger's page is an `NSOutlineView` with drag reordering through its data source's pasteboard writer, or a `UICollectionView` with `UICollectionViewDragDelegate` and `UICollectionViewDropDelegate`; files come in through `NSOpenPanel` or `UIDocumentPickerViewController`, or a drop on the Files pane, with an `NSProgressIndicator` or `UIProgressView` per upload.
- **WinUI 3**: Host the feature in a `NavigationView` (or a `SplitView`) whose pane `ListView` is the Sites level: each item a `Grid` with a state `FontIcon` (a filled dot or a pause glyph, `Foreground` from `SystemFillColorSuccessBrush` / `SystemFillColorCautionBrush`, `AutomationProperties.Name` "Active" or "Inactive") and the title, no secondary line, and a final "Archived (N)" item set apart by a bottom `Border` on the last site's `ListViewItem`. Map the path to a `Frame.Navigate` target per `SitesView` kind. A topic's bar is a `CommandBar` (or a `StackPanel` of `Button`s) under the title, with Extend a `DropDownButton` and Settings… at the end; the inactive notice an `InfoBar` with `Severity="Warning"` and `IsClosable="False"`. Data, Files and Archived are `ListView`s with a `Grid` header and `SelectionMode="Extended"` (WinUI 3 has no `DataGrid`). The settings dialog and the wizard are fixed-size `ContentDialog`s; a `ContentDialog` cannot host a second dialog, so the unsaved-changes guard is an in-dialog overlay; settings' section list is a `ListView` beside the section, with `TextBox`, `RadioButtons`, `ToggleSwitch` and `ComboBox` fields. Confirm with `ContentDialog` (`DefaultButton="Close"`, primary button styled destructive). Drive the clock with a `DispatcherQueueTimer` at 30 seconds, and the JSON viewer with a read-only `TextBox` in `ScrollViewer`, never a `WebView2`. The gallery is a `GridView` with `SelectionMode="Single"`, and the arranger's page a `TreeView` with `CanDragItems` and `CanReorderItems`, with palette chips as `CanDrag` elements setting `DataPackage` text; files come in through `FileOpenPicker` or `AllowDrop` on the Files pane, with a `ProgressBar` per upload and a `CancellationTokenSource`.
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

- **Decision**: Settings Save sends one PATCH with only the changed fields, the layout's document among them, built by plain functions outside React.
  **Rationale**: The backend refuses an empty body, a partial body never overwrites a field changed elsewhere, and the rules are tested without a render. Folding the layout into the same draft means one Save for everything the dialog shows.
  **Approved**: pending

- **Decision**: A site's writes are owned by its pane and shared with its button bar, and the pane shows the most recent failure under the summary line.
  **Rationale**: The bar's buttons sit in the pane, directly under the title row, so the failure shows beside what caused it; one place for failures means one message, the newest.
  **Approved**: pending

- **Decision**: The settings dialog diffs against the site it was seeded from.
  **Rationale**: The site read polls, so diffing against the latest read would turn someone else's change into a pending edit that Save would revert.
  **Approved**: pending

- **Decision**: The settings dialog refuses a reserved slug (`RESERVED_SITE_SLUGS` in `sites-path.ts`) before saving, though the backend refuses it too.
  **Rationale**: The grammar owns those first segments, so a site slugged `archived` could not be opened from these paths, and `new` opens the new site wizard. Checking in the client fails faster and keeps the list beside the grammar that needs it.
  **Approved**: pending

- **Decision**: A failed background refetch of an open site keeps the cached site on screen with the error inline.
  **Rationale**: The site polls every 30 seconds, so one transient failure would otherwise blank a page that is still accurate; the full error replaces the page only when nothing is cached.
  **Approved**: pending

- **Decision**: Template names, lifespan tone colours and the next sweep step each have one shared definition (`siteTemplateName`, `LIFESPAN_TONE_CLASS`, `nextSweepStep`).
  **Rationale**: The summary line, the Archived table, the settings dialog and the wizard word and colour the same facts; one definition keeps them from drifting apart.
  **Approved**: pending

- **Decision**: The wizard is a route (`new`, `new/<template>`) drawn as a dialog over the select hint, and a member at that route sees only the select hint.
  **Rationale**: A link can open the wizard on Name with a template chosen, the browser's Back closes the wizard, and the stack stays behind it; the backend refuses a member's create, so the client never offers it.
  **Approved**: pending

- **Decision**: Custom sites are arranged in the wizard and checked by the backend's validator before Create; template sites skip Arrange and send only their key.
  **Rationale**: The validator is the one judge of a page, so a fault shows on the step that made it rather than as a refused create; a template's page is already valid and stays linked to its key.
  **Approved**: pending

- **Decision**: The slug follows the title until it is edited by hand, and its rules (pattern, reserved slugs, the slug a title gives) mirror the backend's. The reserved set spreads the path grammar's `RESERVED_SITE_SLUGS` and adds only the route segments.
  **Rationale**: Most people never need to touch the slug, and a slug checked in the client as it is typed means the backend's refusal is the rare case of a site created elsewhere in the meantime. Building on the grammar's own list keeps the two from drifting: a segment the grammar claims is reserved in the wizard too.
  **Approved**: pending

- **Decision**: The arranger is one component, used by the wizard and by the settings dialog's Layout section, over pure document edits that refuse in place of erroring.
  **Rationale**: One arranger means one set of rules for creating and changing a page; pure edits test without a render, and a refused edit returning the same document lets the component tell "nothing happened" by identity.
  **Approved**: pending

- **Decision**: A palette chip is disabled with its reason rather than failing when pressed, and adds into the selected container when that container accepts it.
  **Rationale**: The reader learns the page's limits before trying, and placing an element where the selection is matches how the page is being built.
  **Approved**: pending

- **Decision**: A changed layout is checked by the validator before Save sends anything, and its PATCH never carries `templateKey`.
  **Rationale**: Changing a page must not change what template the site says it came from; the validator runs first so a refused save never leaves the reader guessing.
  **Approved**: pending

- **Decision**: The Done step shows the exact `adh` commands for the new site, built from its page alone, with placeholders where the values go.
  **Rationale**: The next thing a new site needs is data; a command that works when pasted, against the key the page actually reads, is the shortest path to a live page. A template's sample data is the gallery's demo content, not the reader's: putting it in the command pasted someone else's text, with escaped line breaks, into the new site.
  **Approved**: pending

- **Decision**: The wizard is built to the multi-step-dialog block: one size on every step, one footer with Back at the left, and only the steps that apply listed.
  **Rationale**: A dialog that resized per step moved its buttons under the pointer and wrapped its step track; one size, with the body scrolling, keeps every control where it was, and a track that lists Arrange for a template counted a step the reader never sees.
  **Approved**: pending

- **Decision**: The Files topic checks size and type in the browser, uploads straight to storage, and names each backend refusal in a sentence.
  **Rationale**: A file that would be refused never costs an upload; presigned uploads keep the bytes off the API; and the reader is told what to do, not a code.
  **Approved**: pending

- **Decision**: Access and Lifespan are shared fields (`SiteVisibilityField`, `SiteLifespanFields`) used by the settings dialog and the wizard.
  **Rationale**: The same choices read the same way in both places, and a fix to one is a fix to both.
  **Approved**: pending

- **Decision**: Archived sites are a detail of their own, opened by the "Archived (N)" row at the end of the rail, with their acts in a bar over a selectable table.
  **Rationale**: The former card under the list table had row buttons and folded open and shut; with the list moved into the rail, a full-pane table with a bar is the same shape as every other topic (hierarchical-topic-detail `end-with-non-record-rows`).
  **Approved**: yes

- **Decision**: Log streams have no Clear, and Clear… on data is disabled on a site that is not active.
  **Rationale**: The backend has no route to clear a log stream and refuses data writes on a site that is not active, so the bar matches what the backend allows.
  **Approved**: pending

- **Decision**: A visitor gets its own component, `AdhSitesVisitorFeature`, at the same paths, rather than a third role inside `AdhSitesFeature`.
  **Rationale**: The member feature rests on a workspace scope, a tenant and the rail stack, none of which a signed-out reader has. A separate entry needs none of them, shares the grammar, the badges, the clock and the data hooks, and has no management control to hide.
  **Approved**: pending

- **Decision**: The visitor view draws one not-available state for a private, inactive, archived or missing site and for every manager path, and lists only active sites.
  **Rationale**: Saying "private" or "inactive" would tell a stranger the site exists. Sign in is offered only when signed out, because a signed-in visitor is already the account it would have been shared with, or is not.
  **Approved**: pending

- **Decision**: The list is the rail. The detail with nothing selected is the select hint, and a site row carries its title and a state icon with no subtitle.
  **Rationale**: The former list table repeated the rail beside it, and row subtitles (template, state, time) made every row two lines that said what the summary line says. The no-row-subtitles rule holds for every hub list; this redesign fixes Sites, and the other lists are named as known gaps in the planning record.
  **Approved**: yes

- **Decision**: A site opens three topics for a manager, Page, Data and Files, each under a title row and a button bar; Page's bar is the site's, with the summary line under it, and Data's and Files' bars hold only their rows' actions, as the approved site-detail mockup draws them.
  **Rationale**: The Data and Files cards were stacked on the settings page, away from the page they feed; as topics they sit one click from the page, and the frame tells the reader which site they are in.
  **Approved**: yes

- **Decision**: The site's button bar sits in the detail pane, directly under the title row, and holds the site's acts; the title row holds only the title, the actions slot, API and help.
  **Rationale**: Controls hoisted into the detail header were crowded beside the title and could not draw their own errors; one bar in the pane is the same for every feature on the host (detail-header `title-row-contents`, button-bar `settings-at-the-right`).
  **Approved**: yes

- **Decision**: The site's facts (state, visibility, lifespan, template, last data, address) are a read-only summary line; they change only in Settings.
  **Rationale**: The former header held a state menu, a visibility menu and a lifespan control, three ways to change settings outside Settings; a line of facts tells the reader where the site stands without inviting a change by accident.
  **Approved**: yes

- **Decision**: Settings is a dialog over the page, built to the settings-dialog block, with Layout as one of its sections; there is no settings page and no layout page.
  **Rationale**: A site's settings are a short bounded set, edited beside the site, which stays in view behind the dialog. Teams, Organizations and Ecosystems keep their settings panes, because theirs are places with sub-topics.
  **Approved**: yes

- **Decision**: The retention for archived sites is 1 to 90 days in the dialog, set for every site at once from the Archived bar.
  **Rationale**: The approved mockup offers 1 to 90; the backend accepts up to 365, so a longer value set elsewhere still reads correctly and only the dialog refuses to save one.
  **Approved**: pending

- **Decision**: The empty list offers one New site action and no template starters.
  **Rationale**: The starters repeated the wizard's first step; one action leads to the same gallery with the room to show it.
  **Approved**: pending

- **Decision**: A site with a page and no data tells a manager, per part of the page, what is missing in a visitor's words and the command that sends it; a visitor sees one plain empty state and never a hole.
  **Rationale**: The former placeholder, "<Element type>: waiting for data", named an internal type and said nothing of how to fix it (empty-state `no-internal-names`). The commands come from one place (`sitePartCommands`) so the Done step, the Data bar and the waiting states never disagree.
  **Approved**: yes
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

The feature separates its concerns: the path grammar, the time wording, the settings-form rules, the slug rules, the document edits, the prop kinds, the push commands and the file checks are plain modules with no React, the scope and clock live in one provider, and each pane is its own module over the shared data client. The statuses above were measured against the implementation before the adh-sites-ui redesign (2026-12-03), and the redesign's own code is not written yet: they hold for the plain modules it keeps, and each is checked again when the redesigned panes land. Vitest suites cover the grammar, the time wording, the form rules, the slug rules, the document edits, the prop kinds, the push commands, the file checks, the visitor view, the wizard and the arranger; the redesigned select hint, archived detail, topics, button bar, settings dialog, Data and Files topics and waiting states have no test yet, so unit-test coverage is partial. Every failure has a visible place: scope and list errors in the detail panel with Try again, write errors under the summary line, save errors above the settings footer, destructive-act errors inside their confirms, and the feature guard as its own state. Every bar button is labelled, every icon-only control and table has an accessible name, and every drag in the arranger has a keyboard or click equivalent. The URL grammar makes every view linkable. Colours are the theme's `apt-*` tokens only. Authorization is the backend's: the feature shows the bar, the summary line, the topics, the settings dialog, the archived detail and the wizard only to a manager, and the backend refuses any write it does not allow. Contrast is partial because the state icon, the lifespan tones and dim captions have not been measured, the open question on `token-contrast`. Strings are English literals with no externalization, so no-hardcoded-strings fails.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.1.1 | 2026-12-03 | Mike Fullerton | Phase 3: the gallery thumbnail passes the template's sampleSite as site |
| 2.1.0 | 2026-12-03 | Mike Fullerton | adh-sites-ui redesign: list is the rail, Page/Data/Files topics, button bar and summary line, settings dialog with Layout, Archived detail, waiting states, multi-step wizard |
| 2.0.0 | 2026-12-02 | Mike Fullerton | Wizard keeps one size on every step and scrolls its body; step track reads Arrange; Done snippets wrap; push commands built from the new site alone (placeholders, Markdown heredoc), never template sample data |
| 1.4.0 | 2026-12-02 | Mike Fullerton | Add named-ecosystem-scope: a host may open Sites on one named ecosystem (a product's Sites row), as its manager; vector adh-sites-079 |
| 1.3.0 | 2026-12-01 | Mike Fullerton | Phase 10: the visitor view (AdhSitesVisitorFeature: owner header, active-site cards, slim site bar, one not-available state with Sign in when signed out), useSitesNow and the shared siteDisplayName (vectors 070-077) |
| 1.2.0 | 2026-12-01 | Mike Fullerton | Phase 9: the new site wizard and template gallery, the arranger and prop editor, document edits, slug rules (reserved set built on RESERVED_SITE_SLUGS), push commands, the layout view and Edit layout, the Files card, shared access fields, New site enabled for managers, and the new and layout path views |
| 1.1.1 | 2026-12-01 | Mike Fullerton | Point the review-fix vectors 028-033 at their tests |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Review fixes: reserved slugs refused in settings, seed-diffed form, refetch errors inline, empty-state write error, shared template, tone and sweep-step helpers |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial ingredient for the ADH Sites phase 8 feature |
