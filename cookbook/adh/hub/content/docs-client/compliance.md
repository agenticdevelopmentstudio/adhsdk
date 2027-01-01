
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | Access Patterns |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | failed | Access Patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes: `docs.ts` owns no HTTP call, wire-shape
knowledge, or taxonomy logic of its own — every operation is either a
direct forward to `markdownApi`/`taxonomyApi` or a one-line marker merge
(`doc-marker-on-create`, `list-scoped-to-doc-marker`). `must-unit-test-business-logic`
passes: `docs/__tests__/docs.test.ts` holds one passing test for each of
the twelve conformance vectors (HDD-001 to HDD-012), running the real /v1
pager over a stubbed `fetch`. `must-handle-documented-error-codes` is partial: only `createCategory`'s
409 is mapped to a friendly message (`create-category-conflict-message`);
every other documented backend status this client's calls can receive —
403, 404, 500 — propagates unmodified with no per-status handling
(`errors-propagate-unmodified`). `must-paginate-collection-endpoints` fails: `list`
requests a fixed 200-row page with no cursor and no follow-up fetch
(`list-page-size-fixed`), so a corpus larger than 200 silently loses rows.
`should-make-operations-safe-to-repeat` is partial: `createCategory` is deliberately
idempotent when re-posting an existing name under its current parents, but
`create` is not idempotent at all (`create-not-idempotent`) and a repeated
`remove` on an already-removed id is not guaranteed to be a no-op.
`should-collect-only-what-is-needed` passes: every field sent to the backend is either
caller-supplied content/category/tags/note or the fixed `doc: true`
marker; no additional data is collected or appended.

