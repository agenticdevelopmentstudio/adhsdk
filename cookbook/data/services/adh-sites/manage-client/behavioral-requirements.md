
### The calls

- **authed-json**: Every call MUST go through `authedJson` with `cache: "no-store"`, and a body, when there is one, MUST be sent as JSON.
- **encode-segments**: Every path segment taken from an argument (ecosystem id, slug, owner handle, data key) MUST be encoded with `encodeURIComponent`.
- **read-all-pages**: `fetchManagedSites` and `fetchOwnerSites` MUST read every page: each request asks for `limit=200` through `withV1Query`, passes the previous page's `nextCursor` as `cursor`, and the reads stop at the first page whose `nextCursor` is null or absent. The rows MUST be returned in the backend's order, concatenated; a page with no `sites` field adds no rows.
- **list-managed**: `fetchManagedSites(ecosystemId, { state? })` MUST GET `/api/ecosystem/sites/<ecosystemId>`, sending `state` only when it is given. Without `state`, the backend lists the active and inactive sites.
- **fetch-site**: `fetchManagedSite(ecosystemId, slug)` MUST GET `/api/ecosystem/sites/<ecosystemId>/<slug>` and return the body's `site`.
- **update-site**: `updateManagedSite(ecosystemId, slug, patch)` MUST PATCH the site's path with the patch as the body and return the body's `site`.
- **set-state**: `setManagedSiteState(ecosystemId, slug, state)` MUST POST `{ state }` to the site's `/state` and return the body's `site`.
- **extend-site**: `extendManagedSite(ecosystemId, slug)` MUST POST to the site's `/extend` with no body and return the body's `site`.
- **delete-site**: `deleteManagedSite(ecosystemId, slug)` MUST DELETE the site's path and resolve with nothing.
- **settings-read**: `fetchSitesSettings(ecosystemId)` MUST GET `/api/ecosystem/sites/<ecosystemId>/settings` and return the body's `settings`.
- **settings-save**: `saveSitesSettings(ecosystemId, settings)` MUST PUT the settings to the same path and return the body's `settings`, as saved.
- **clear-data**: `clearManagedSiteData(ecosystemId, slug, key)` MUST DELETE the site's `/data/<key>` and resolve with nothing.
- **owner-list**: `fetchOwnerSites(owner)` MUST GET `/api/sites/<owner>` with no `state`, every page, returning the active sites the caller may see and the inactive sites of ecosystems the caller manages.
- **feature-off**: `isSitesFeatureOff(err)` MUST read the thrown error's `status` (through `httpStatus`) and `code` properties, and MUST be true only for status 404 with code `feature_not_enabled` or status 403 with code `feature_removed`, and false for any other error, a plain `Error`, or `null`.
- **errors-propagate**: The calls MUST NOT catch errors: a refusal or network failure rejects the returned promise with the error `authedJson` throws.

### The hooks

- **query-keys**: `adhSitesKeys` MUST put every key under `all` (`["adh-sites"]`), followed by the tenant: `managed(tenant, ecosystemId, state = null)`, `site(tenant, ecosystemId, slug)`, `settings(tenant, ecosystemId)` and `owner(tenant, owner)`, each adding its kind and arguments. A hook given an undefined argument MUST key its entry with an empty string in that place.
- **toolkit-client**: Every hook MUST run on the client from `useToolkitQueryClient`, passed explicitly to `useQuery` or `useMutation`, and every read MUST be keyed by `useTenantId`.
- **managed-list-hook**: `useManagedSites(ecosystemId, state?)` MUST read `fetchManagedSites` under `managed(tenant, ecosystemId, state ?? null)`, be enabled only when `ecosystemId` is given, refetch on window focus and every 30 seconds.
- **site-hook**: `useManagedSite(ecosystemId, slug)` MUST read `fetchManagedSite` under `site(...)`, enabled only when both are given.
- **settings-hook**: `useSitesSettings(ecosystemId)` MUST read `fetchSitesSettings` under `settings(...)`, enabled only when `ecosystemId` is given.
- **owner-hook**: `useOwnerSites(owner)` MUST read `fetchOwnerSites` under `owner(...)`, enabled only when `owner` is given, refetch on window focus and every 30 seconds.
- **mutations**: `useAdhSiteMutations(ecosystemId)` MUST return `update` (`{ slug, patch }`), `setState` (`{ slug, state }`), `extend` (`{ slug }`), `remove` (`{ slug }`), `saveSettings` (the settings) and `clearData` (`{ slug, key }`), each calling its plain call with the hook's ecosystem.
- **invalidate-all**: Each mutation MUST invalidate every query under `adhSitesKeys.all` on success, so every list, site, settings and data read refreshes; a failed mutation MUST invalidate nothing.
- **no-ecosystem-write**: A mutation run while `ecosystemId` is undefined or empty MUST fail with "No ecosystem for this site yet" and send no request.

