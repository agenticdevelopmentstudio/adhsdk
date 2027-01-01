
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | partial | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | reliability |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | access-patterns |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | failed | access-patterns |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

**should-separate-ui-logic-and-data**: passed. Each of the three domains — research
documents, legacy bucket/schema definitions, and taxonomy writes — is its
own module with its own route constants and its own exported API object,
and wire.ts isolates every backend shape from all three. The one crossing
point, `markdownApi.createCategory` posting to the markdown surface instead
of the generic taxonomy door, is deliberate and documented in taxonomy.ts's
own header comment.

**must-unit-test-business-logic**: passed. All 18 conformance vectors (HDM-001 to
HDM-018) have a test whose title leads with the vector id: markdown.test.ts
(fallback helpers, `routeAvailable`, conflict mapping, the `list` query),
schemas.test.ts (duplicate table names, rollback, `get` swallowing errors,
`list` scoping) and taxonomy.test.ts (`removeCategoryParent`).

**should-return-typed-errors**: partial. `markdownApi.publish` and
`.createCategory` each catch a 409 and rethrow a friendly message, and
`schemasApi.create` does the same for the parent bucket; every other
markdown.ts/taxonomy.ts operation lets its error propagate unmodified.
`schemasApi.get`, by contrast, catches every error indiscriminately and
discards it — the schemas-get-swallows-errors requirement.

**should-retry-transient-failures**: partial. `schemasApi.create` has an explicit
compensating rollback (delete every table it created, then the parent
bucket) if a child-table insert fails partway, stating its own goal is
avoiding an orphaned half-built schema. `schemasApi.update`'s table-reconcile
loop has no equivalent path — the schemas-update-reconcile-has-no-rollback-or-lock requirement.

**must-detect-corrupt-data**: partial. `assertUniqueTableNames` stops a caller from
creating or renaming into a client-side duplicate before any request is
sent, and `update`'s delete-before-add ordering is explicitly sequenced to
avoid racing the backend's unique index. The same operation's reconcile can
still leave a schema with a half-applied set of tables if one request in
the sequence fails, with nothing to detect or repair it — the
schemas-update-reconcile-has-no-rollback-or-lock requirement.

**should-make-operations-safe-to-repeat**: partial. `removeCategoryParent`, `deleteCategory`,
and `deleteTag` are each documented as safe to call twice, and
`createCategory` re-posting an existing name is documented as idempotent
when every requested parent is already one of its parents. Create/update/
delete on `markdownApi` and `schemasApi` are ordinary POST/PUT/DELETE with
no such guarantee, and `schemasApi.update`'s reconcile step is the one
operation this package documents no idempotency story for at all.

**must-handle-documented-error-codes**: partial. Three call sites (`markdownApi.publish`,
`markdownApi.createCategory`, `schemasApi.create`) map a 409 to a message a
form can show directly; every other call — including taxonomy.ts's own
documented 409/400 cases on `addCategoryParent` — surfaces the raw thrown
error to its caller with no client-side translation.

**must-paginate-collection-endpoints**: failed. `markdownApi.list` has no cursor or page
parameter — it always requests the fixed 200-row page — and
`schemasApi.list`/`.get` fetch every bucket and bucket-type row with no
filter at all, relying on the generic CRUD endpoint's own roughly 500-row
cap; a workspace or ecosystem past either limit silently loses rows with no
signal that more exist.

**must-make-user-facing-strings-localizable**: failed. Every user-facing error message this
package produces — the route-conflict message, the category-conflict
message, the duplicate-table-name message, and the bucket-conflict message
— is a hardcoded English literal with no localization hook.

**should-collect-only-what-is-needed**: passed. None of the four files persist anything
client-side or add fields beyond what each backend route already expects;
every request body sent is exactly the caller-supplied input, or its
`compact()`-filtered subset for a PUT, and no telemetry, analytics, or
logging call reads any of it.

