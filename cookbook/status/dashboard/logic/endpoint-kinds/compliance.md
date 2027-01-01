
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

**Separation of concerns.** The module owns only the vocabulary. Classification of deploy-backed kinds stays with the engine, and it re-exports rather than restating the engine's set.

**Unit test coverage.** `endpoint-kinds.test.ts` covers vectors 001 to 007 and 010 to 012. Vectors endpoint-kinds-008 and endpoint-kinds-009 are skipped: they assert type errors (a readonly tuple has no `push`; `"tcp"` is not an `EndpointKind`), which vitest does not check.

**Explicit error handling.** The guard returns `false` for any non-member rather than throwing, and the result is typed as a predicate so callers must branch on it.

**Data integrity.** Within status-web the list, type and guard cannot drift apart. The status server restates the same list by hand with no parity test, and nothing checks that `NON_DEPLOY_KINDS` stays a subset of `ENDPOINT_KINDS`, so cross-package agreement rests on review.

