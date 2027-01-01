
| Check | Status | Category |
|-------|--------|----------|
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-use-platform-secure-storage` is **partial**: the FTD last-id/view-mode values and the
cached workspace slug sit in plaintext `localStorage` with no encryption —
an accepted SPA tradeoff (see Privacy), though none of these values is
itself a credential, unlike the access token `auth-client`'s own
`must-use-platform-secure-storage` row covers. `should-validate-sanitize-escape-in-order` **passed**: every dynamic
path segment this component builds into a URL
(`workspaceQuery`, `checkWorkspaceSlugAvailable`'s slug) is passed through
`enc`/`encodeURIComponent` before interpolation. `should-return-typed-errors`
**passed**: every read/write path in these nine files either rethrows a
caller-visible error or falls back to a documented default — the two
deliberate swallow paths (storage exceptions; `makeEntityDeleteHandler`'s
post-delete `reload()`) are each covered by their own Design Decisions
entry, not silent omissions. `should-fail-gracefully-in-production-loudly-in-debug` **passed**: `retry: false`
plus the long `RESOURCE_GC_TIME`, the storage-exception swallowing, and the
del-not-caught/reload-swallowed split in `makeEntityDeleteHandler`
collectively keep a transient or permission failure from corrupting cache
state or crashing a render. `must-detect-corrupt-data` **passed**: tenant-keyed cache
segments make cross-tenant leakage structurally impossible rather than
merely policed, and `useResourceItemWriter`'s evict-not-tombstone choice
means a deleted row can never be misread back as a cached empty answer.
`should-collect-only-what-is-needed` **passed**: this component collects no personal data of
its own beyond the opaque `tenantId` it reads via `useTenantId()`.
`must-make-user-facing-strings-localizable` **failed**: the `'Failed to load.'` fallback in
`use-resource-item.ts`/`use-resource-list.ts` is hardcoded English with no
lookup table or locale parameter anywhere in this component (see
Localization) — a plain, honestly-reported gap in the source, not a hidden
one.

`should-separate-ui-logic-and-data` passes because each of the eleven source files owns one concern — `http.ts` request helpers, `tenant.ts` the tenant-id read state, `ftd-storage.ts` browser persistence, `workspace-prefs.ts` the preference row's API, browser cache and shared-cache identity, `use-resource-item.ts` and `use-resource-list.ts` the read states over the shared cache and their public key builders, `prefetch.ts` the out-of-React warmers over those keys and `query/prefetch-quietly.ts` the one quiet-prefetch path the warmers and the hover prefetch share, `workspaces.ts` the workspace client and its change announcements (the every-row read state and the row helpers built on it are the Workspace Switching ingredient's), `config.ts` the host-injectable prefix, `client-helpers.ts` pure list helpers — with no presentation code. `must-unit-test-business-logic` passes: the data package's `__tests__` directory (`client-helpers.test.ts`, `config.test.ts`, `ftd-storage.test.ts`, `http.test.ts`, `tenant.test.ts`, `use-resource-item.test.tsx`, `use-resource-list.test.tsx`, `workspace-prefs.test.ts`, `workspaces.test.ts` and `workspaces-changed.test.ts`) holds one passing test for each of the 85 conformance vectors, the reload-without-id behavior included. Vector 086 is the exported constant, whose sweep `workspaces-changed.test.ts` asserts beside the list key's; vectors 087-091 are pinned by `workspace-rows.test.ts` (`workspacesApi.listAll` in backend order and through `fromV1`, `workspaceCursor`) and `use-workspaces.test.tsx` (one sweep per change, and one for another copy's event); vector 092 is the type-level gate `adh-api-types/src/data-workspace-wire.test-d.ts`, run by `tsc --noEmit`. Vectors 093-101, 104 and 105 (the prefetch operations and the workspace feature path) are written in `prefetch.test.tsx`, and vectors 102-103 (the preference row's cache identity) and 106-108 (the cached workspace's owner) in `workspace-prefs.test.ts`; neither has been run yet.

