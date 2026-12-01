
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| adh-sites-manage-client-001 | read-all-pages, list-managed | `fetchManagedSites("eco_1")`; first page `nextCursor: "c2"`, second `null` | slugs `["a", "b"]`; GET `/api/ecosystem/sites/eco_1?limit=200` then `…?limit=200&cursor=c2` (manage-client.test.ts "follows nextCursor across two pages and returns every site") |
| adh-sites-manage-client-002 | list-managed, encode-segments | `fetchManagedSites("eco/1", { state: "archived" })` | GET `/api/ecosystem/sites/eco%2F1?state=archived&limit=200` ("sends the state when one is asked for, and encodes the ecosystem") |
| adh-sites-manage-client-003 | fetch-site | `fetchManagedSite("eco_1", "status")` | GET `/api/ecosystem/sites/eco_1/status`, returns the site ("fetchManagedSite reads the site") |
| adh-sites-manage-client-004 | update-site | `updateManagedSite("eco_1", "status", { title: "New", lifespan: { restartOnPush: true } })` | PATCH `/api/ecosystem/sites/eco_1/status` with that body ("updateManagedSite patches the site with the patch") |
| adh-sites-manage-client-005 | set-state | `setManagedSiteState("eco_1", "status", "archived")` | POST `/api/ecosystem/sites/eco_1/status/state` with `{ state: "archived" }` ("setManagedSiteState posts the state") |
| adh-sites-manage-client-006 | extend-site | `extendManagedSite("eco_1", "status")` | POST `/api/ecosystem/sites/eco_1/status/extend` with no body ("extendManagedSite posts to extend with no body") |
| adh-sites-manage-client-007 | delete-site, encode-segments | `deleteManagedSite("eco_1", "my site")` | DELETE `/api/ecosystem/sites/eco_1/my%20site` ("deleteManagedSite deletes the site") |
| adh-sites-manage-client-008 | clear-data, encode-segments | `clearManagedSiteData("eco_1", "status", "a/b")` | DELETE `/api/ecosystem/sites/eco_1/status/data/a%2Fb` ("clearManagedSiteData deletes the encoded data key") |
| adh-sites-manage-client-009 | settings-read, settings-save | `fetchSitesSettings("eco_1")` answered `{ settings: { archivedDeleteAfterDays: 7 } }`; `saveSitesSettings("eco_1", { archivedDeleteAfterDays: 30 })` answered `{ settings: { archivedDeleteAfterDays: 30 } }` | GET `…/eco_1/settings` returns `{ archivedDeleteAfterDays: 7 }`; PUT `…/eco_1/settings` with the settings returns them ("fetchSitesSettings reads them", "saveSitesSettings puts them") |
| adh-sites-manage-client-010 | owner-list, read-all-pages | `fetchOwnerSites("acme")`, first page `nextCursor: "n"` | GET `/api/sites/acme?limit=200` then `…?limit=200&cursor=n`; slugs `["a", "b"]` ("reads the visitor list by handle, following its cursor") |
| adh-sites-manage-client-011 | feature-off | thrown errors with `status` 404 and `code` `feature_not_enabled`; `status` 403 and `code` `feature_removed` | `true`; `true` ("is true for 404 feature_not_enabled", "is true for 403 feature_removed") |
| adh-sites-manage-client-012 | feature-off | thrown errors with `status`/`code` 404 `site_not_found` and 403 `feature_not_enabled`; `new Error("boom")`; `null` | `false` for each ("is false for any other refusal") |

