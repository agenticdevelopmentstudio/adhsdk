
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
| adh-sites-087 | visitor-moved | owner `mikefullerton`, path `["narratives-run"]`, the list's row has `address.ecosystem` `narratives` | `onMoved("/narratives/sites/narratives-run")` (visitor-feature.test.tsx "tells the host the address the site has now") |
| adh-sites-088 | visitor-moved | the row's address names `mikefullerton`; then the list view with a row at another ecosystem | `onMoved` not called either time ("says nothing when the site is asked for at its own address", "says nothing on the list, whatever addresses its sites have") |
| adh-sites-089 | visitor-moved | a site at another address, no `onMoved` given | the live site draws ("draws without an onMoved, as a host that does not redirect mounts it") |
