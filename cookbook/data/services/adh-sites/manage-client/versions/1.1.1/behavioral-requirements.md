
### The calls

- **authed-json**: Every call MUST be made with `cache: "no-store"`, and a body, when there is one, MUST be sent as JSON. Every call that reads a response body MUST go through `authedJson`; the two bodiless deletes (`deleteManagedSite`, `clearManagedSiteData`) MUST go through `authedRequest`, so a `204 No Content` is a success (`authedJson` throws on a 204).
- **encode-segments**: Every path segment taken from an argument (ecosystem id, slug, owner handle, data key) MUST be encoded with `encodeURIComponent`.
- **read-all-pages**: `fetchManagedSites` and `fetchOwnerSites` MUST read every page: each request asks for `limit=200` through `withV1Query`, passes the previous page's `nextCursor` as `cursor`, and the reads stop at the first page whose `nextCursor` is null or absent. The rows MUST be returned in the backend's order, concatenated; a page with no `sites` field adds no rows.
- **list-managed**: `fetchManagedSites(ecosystemId, { state? })` MUST GET `/api/ecosystem/sites/<ecosystemId>`, sending `state` only when it is given. Without `state`, the backend lists the active and inactive sites.
- **fetch-site**: `fetchManagedSite(ecosystemId, slug)` MUST GET `/api/ecosystem/sites/<ecosystemId>/<slug>` and return the body's `site`.
- **update-site**: `updateManagedSite(ecosystemId, slug, patch)` MUST PATCH the site's path with the patch as the body and return the body's `site`.
- **set-state**: `setManagedSiteState(ecosystemId, slug, state)` MUST POST `{ state }` to the site's `/state` and return the body's `site`.
- **extend-site**: `extendManagedSite(ecosystemId, slug)` MUST POST to the site's `/extend` with no body and return the body's `site`.
- **delete-site**: `deleteManagedSite(ecosystemId, slug)` MUST DELETE the site's path through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **settings-read**: `fetchSitesSettings(ecosystemId)` MUST GET `/api/ecosystem/sites/<ecosystemId>/settings` and return the body's `settings`.
- **settings-save**: `saveSitesSettings(ecosystemId, settings)` MUST PUT the settings to the same path and return the body's `settings`, as saved.
- **clear-data**: `clearManagedSiteData(ecosystemId, slug, key)` MUST DELETE the site's `/data/<key>` through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **owner-list**: `fetchOwnerSites(owner)` MUST GET `/api/sites/<owner>` with no `state`, every page, returning the active sites the caller may see and the inactive sites of ecosystems the caller manages.
- **feature-off**: `isSitesFeatureOff(err)` MUST read the thrown error's `status` (through `httpStatus`) and `code` properties, and MUST be true only for status 404 with code `feature_not_enabled` or status 403 with code `feature_removed`, and false for any other error, a plain `Error`, or `null`.
- **errors-propagate**: The calls MUST NOT catch errors: a refusal or network failure rejects the returned promise with the error `authedJson` or `authedRequest` throws.

### The hooks

- **query-keys**: `adhSitesKeys` MUST put every key under `all` (`["adh-sites"]`), followed by the tenant: `managed(tenant, ecosystemId, state = null)`, `site(tenant, ecosystemId, slug)`, `settings(tenant, ecosystemId)` and `owner(tenant, owner)`, each adding its kind and arguments. A hook given an undefined argument MUST key its entry with an empty string in that place.
- **toolkit-client**: Every hook MUST run on the client from `useToolkitQueryClient`, passed explicitly to `useQuery` or `useMutation`, and every read MUST be keyed by `useTenantId`.
- **managed-list-hook**: `useManagedSites(ecosystemId, state?)` MUST read `fetchManagedSites` under `managed(tenant, ecosystemId, state ?? null)`, be enabled only when `ecosystemId` is given, refetch every 30 seconds, and refetch on every window focus (`refetchOnWindowFocus: 'always'`, because the toolkit client's 5-minute `staleTime` would otherwise skip a focus re-read).
- **site-hook**: `useManagedSite(ecosystemId, slug)` MUST read `fetchManagedSite` under `site(...)`, enabled only when both are given, and poll like the lists: every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`), since the list polls use other keys and never refresh an open site.
- **settings-hook**: `useSitesSettings(ecosystemId)` MUST read `fetchSitesSettings` under `settings(...)`, enabled only when `ecosystemId` is given.
- **owner-hook**: `useOwnerSites(owner)` MUST read `fetchOwnerSites` under `owner(...)`, enabled only when `owner` is given, refetch every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`).
- **mutations**: `useAdhSiteMutations(ecosystemId)` MUST return `update` (`{ slug, patch }`), `setState` (`{ slug, state }`), `extend` (`{ slug }`), `remove` (`{ slug }`), `saveSettings` (the settings) and `clearData` (`{ slug, key }`), each calling its plain call with the hook's ecosystem.
- **invalidate-all**: Each mutation MUST invalidate every query under `adhSitesKeys.all` on success, so every list, site, settings, data and logs read refreshes; a failed mutation MUST invalidate nothing. The invalidation MUST NOT be returned from `onSuccess` (it is `void`ed): react-query awaits a returned promise before settling the write, so the write settles first and the reads refetch after.
- **forget-old-slug**: On success, `remove` MUST first `removeQueries` the deleted slug's `site(tenant, ecosystemId, slug)` key, and `update` MUST do the same for the old slug when the patch changes the slug (`patch.slug` given and different). Removal is by prefix, so the slug's data and logs entries go with it (`site(...)` plus `"data"` or `"logs"`, keyed by `SiteDataSection` in [adhsdk.ingredient.adh-sites](cookbook:c476a083-02a4-44ae-ba3e-2544f7dfb3ee) under this key on purpose); otherwise the invalidation would refetch them into a 404.
- **no-ecosystem-write**: A mutation run while `ecosystemId` is undefined or empty MUST fail with "No ecosystem for this site yet" and send no request.

