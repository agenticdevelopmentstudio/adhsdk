
### The calls

- **authed-json**: Every call except `putPresigned` MUST be made with `cache: "no-store"`, and a body, when there is one, MUST be sent as JSON. Every call that reads a response body MUST go through `authedJson`; the three bodiless deletes (`deleteManagedSite`, `clearManagedSiteData`, `deleteManagedSiteFile`) MUST go through `authedRequest`, so a `204 No Content` is a success (`authedJson` throws on a 204).
- **encode-segments**: Every path segment taken from an argument (ecosystem id, slug, owner handle, data key, file id) MUST be encoded with `encodeURIComponent`.
- **read-all-pages**: `fetchManagedSites` and `fetchOwnerSites` MUST read every page: each request asks for `limit=200` through `withV1Query`, passes the previous page's `nextCursor` as `cursor`, and the reads stop at the first page whose `nextCursor` is null or absent. The rows MUST be returned in the backend's order, concatenated; a page with no `sites` field adds no rows.
- **list-managed**: `fetchManagedSites(ecosystemId, { state? })` MUST GET `/api/ecosystem/sites/<ecosystemId>`, sending `state` only when it is given. Without `state`, the backend lists the active and inactive sites.
- **create-site**: `createManagedSite(ecosystemId, body)` MUST POST the `AdhManagedSiteCreate` body to `/api/ecosystem/sites/<ecosystemId>` and return the body's `site`. `title` is the one required field; the rest (`slug`, `description`, `themeKey`, `colorMode`, `visibility`, a partial `lifespan`, `templateKey`, `document`) are optional, and without a `slug` the backend derives one from the title.
- **validate-document**: `validateManagedSiteDocument(ecosystemId, document)` MUST POST `{ document }` to `/api/ecosystem/sites/<ecosystemId>/validate` and return the `AdhSiteValidation` answer unchanged: `{ valid }`, plus `errors` (each `{ pointer, code, message }`) and `truncated` when the document fails. The backend lists at most 100 faults and sets `truncated` when it found more.
- **fetch-site**: `fetchManagedSite(ecosystemId, slug)` MUST GET `/api/ecosystem/sites/<ecosystemId>/<slug>` and return the body's `site`.
- **update-site**: `updateManagedSite(ecosystemId, slug, patch)` MUST PATCH the site's path with the patch as the body and return the body's `site`.
- **set-state**: `setManagedSiteState(ecosystemId, slug, state)` MUST POST `{ state }` to the site's `/state` and return the body's `site`.
- **extend-site**: `extendManagedSite(ecosystemId, slug)` MUST POST to the site's `/extend` with no body and return the body's `site`.
- **delete-site**: `deleteManagedSite(ecosystemId, slug)` MUST DELETE the site's path through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **settings-read**: `fetchSitesSettings(ecosystemId)` MUST GET `/api/ecosystem/sites/<ecosystemId>/settings` and return the body's `settings`.
- **settings-save**: `saveSitesSettings(ecosystemId, settings)` MUST PUT the settings to the same path and return the body's `settings`, as saved.
- **clear-data**: `clearManagedSiteData(ecosystemId, slug, key)` MUST DELETE the site's `/data/<key>` through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **delete-file**: `deleteManagedSiteFile(ecosystemId, slug, fileId)` MUST DELETE the site's `/files/<fileId>` through `authedRequest` and resolve with nothing on any 2xx, a 204 included.
- **upload-file**: `uploadManagedSiteFile(ecosystemId, slug, file, { name?, contentType?, onProgress?, signal? })` MUST, in this order: POST `{ path: "/files/<name ?? file.name>", contentType, sizeBytes: file.size }` to the site's `/files`, where `contentType` is the option when given, else `file.type`, or `application/octet-stream` when the file has no type; PUT the file to the answer's `uploadUrl` with `putPresigned`, passing that content type, `onProgress` and `signal`; then POST to the site's `/files/<id>/complete` with no body. It MUST return the complete answer's `file`, an `AdhSiteFile` without its `url`.
- **upload-cleanup**: When the PUT fails or is aborted, `uploadManagedSiteFile` MUST DELETE the pending file and MUST ignore any failure of that delete. It MUST NOT call complete, and MUST rethrow the PUT's own error.
- **complete-cleanup**: When complete fails with an HTTP status (`httpStatus(err)` defined: the backend answered without completing), `uploadManagedSiteFile` MUST DELETE the pending file, MUST ignore any failure of that delete, and MUST rethrow complete's own error. When complete fails with no HTTP status (a network failure), it MUST NOT delete the file and MUST rethrow the error.
- **refusal-code**: `siteRefusalCode(err)` MUST return the error's `code` when it is a string (for example `slug_taken` or `file_too_large`), and undefined for an error with no code, a plain `Error`, `null` or `undefined`.
- **presigned-put**: `putPresigned(url, body, { contentType, onProgress?, signal? })` MUST PUT `body` to `url` through `XMLHttpRequest` with `withCredentials` false and one header, `Content-Type: <contentType>`, with no `Authorization` header, and MUST resolve with nothing on a 2xx answer.
- **presigned-progress**: When `onProgress` is given, `putPresigned` MUST call it with `(loaded, total)` on each upload progress event. `total` is the event's total when the browser can compute it, and `body.size` otherwise.
- **presigned-failure**: `putPresigned` MUST reject with an `Error` carrying `status`. On a non-2xx answer the status is the answer's and the message is "The upload failed (HTTP <status>)". On a network error the status is 0 and the message is "The upload failed: the storage service could not be reached".
- **presigned-abort**: When `signal` aborts, `putPresigned` MUST abort the request and reject with a `DOMException` named `AbortError` ("The upload was aborted"). A signal that has already aborted MUST reject at once and open no request. The abort listener MUST be removed when the request settles.
- **owner-list**: `fetchOwnerSites(owner)` MUST GET `/api/sites/<owner>` with no `state`, every page, returning the active sites the caller may see and the inactive sites of ecosystems the caller manages.
- **feature-off**: `isSitesFeatureOff(err)` MUST read the thrown error's `status` (through `httpStatus`) and `code` properties, and MUST be true only for status 404 with code `feature_not_enabled` or status 403 with code `feature_removed`, and false for any other error, a plain `Error`, or `null`.
- **errors-propagate**: Apart from the upload's clean-up delete, the calls MUST NOT catch errors: a refusal or network failure rejects the returned promise with the error `authedJson`, `authedRequest` or `putPresigned` throws.

### The hooks

- **query-keys**: `adhSitesKeys` MUST put every key under `all` (`["adh-sites"]`), followed by the tenant: `managed(tenant, ecosystemId, state = null)`, `site(tenant, ecosystemId, slug)`, `settings(tenant, ecosystemId)`, `owner(tenant, owner)`, each adding its kind and arguments, and `files(tenant, ecosystemId, slug)`, which MUST be `site(tenant, ecosystemId, slug)` plus `"files"` so it sits under the site's key. A hook given an undefined argument MUST key its entry with an empty string in that place.
- **toolkit-client**: Every hook MUST run on the client from `useToolkitQueryClient`, passed explicitly to `useQuery` or `useMutation`, and every read MUST be keyed by `useTenantId`.
- **managed-list-hook**: `useManagedSites(ecosystemId, state?)` MUST read `fetchManagedSites` under `managed(tenant, ecosystemId, state ?? null)`, be enabled only when `ecosystemId` is given, refetch every 30 seconds, and refetch on every window focus (`refetchOnWindowFocus: 'always'`, because the toolkit client's 5-minute `staleTime` would otherwise skip a focus re-read).
- **site-hook**: `useManagedSite(ecosystemId, slug)` MUST read `fetchManagedSite` under `site(...)`, enabled only when both are given, and poll like the lists: every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`), since the list polls use other keys and never refresh an open site.
- **settings-hook**: `useSitesSettings(ecosystemId)` MUST read `fetchSitesSettings` under `settings(...)`, enabled only when `ecosystemId` is given.
- **owner-hook**: `useOwnerSites(owner)` MUST read `fetchOwnerSites` under `owner(...)`, enabled only when `owner` is given, refetch every 30 seconds and on every window focus (`refetchOnWindowFocus: 'always'`).
- **files-hook**: `useManagedSiteFiles(ecosystemId, slug)` MUST read `fetchSiteFiles({ kind: "manager", ecosystemId, slug })` under `files(...)`, enabled only when both are given, refetch every 10 minutes (`SITE_FILES_REFETCH_MS`) and on every window focus (`refetchOnWindowFocus: 'always'`), so a listed file's presigned GET `url`, which lives 15 minutes, is replaced before it expires.
- **mutations**: `useAdhSiteMutations(ecosystemId)` MUST return these mutations, each calling its plain call with the hook's ecosystem:
  - `create` (the `AdhManagedSiteCreate` body, resolving with the new site);
  - `update` (`{ slug, patch }`);
  - `setState` (`{ slug, state }`);
  - `extend` (`{ slug }`);
  - `remove` (`{ slug }`);
  - `saveSettings` (the settings);
  - `clearData` (`{ slug, key }`);
  - `uploadFile` (`{ slug, file, name?, contentType?, onProgress?, signal? }`, resolving with the completed file);
  - `deleteFile` (`{ slug, fileId }`).
- **invalidate-all**: Each mutation MUST invalidate every query under `adhSitesKeys.all` on success, so every list, site, settings, data, logs and files read refreshes; a failed mutation MUST invalidate nothing. The invalidation MUST NOT be returned from `onSuccess` (it is `void`ed): react-query awaits a returned promise before settling the write, so the write settles first and the reads refetch after.
- **forget-old-slug**: On success, `remove` MUST first `removeQueries` the deleted slug's `site(tenant, ecosystemId, slug)` key, and `update` MUST do the same for the old slug when the patch changes the slug (`patch.slug` given and different). Removal is by prefix, so the slug's data, logs and files entries go with it (`site(...)` plus `"data"` or `"logs"`, keyed by `SiteDataSection` in [adhsdk.ingredient.adh-sites](cookbook:c476a083-02a4-44ae-ba3e-2544f7dfb3ee) under this key on purpose, and `files(...)`, which is `site(...)` plus `"files"`); otherwise the invalidation would refetch them into a 404.
- **no-ecosystem-write**: A mutation run while `ecosystemId` is undefined or empty MUST fail with "No ecosystem for this site yet" and send no request.

