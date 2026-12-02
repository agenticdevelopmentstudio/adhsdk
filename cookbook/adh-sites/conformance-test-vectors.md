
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

