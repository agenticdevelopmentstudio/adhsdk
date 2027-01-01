
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

**Separation of concerns.** The module holds only the vocabulary, labels, order and guard. Judging problems (bad HTTP states, failed and stuck deploys, platform streaks) stays in the server file, and the client renders the server's verdicts.

**Unit test coverage.** Every conformance vector has a passing test in the module's own test suite: the full order and label map, the guard's accept and reject cases, the absence of the stuck-deploy threshold from the client, and parity with the server file (the test imports the server module and compares the exports).

**Explicit error handling.** The guard returns `false` for any non-member rather than throwing, and its predicate type makes callers branch on the result.

**Data integrity.** The label map's type guarantees every union member has a label in the reference implementation. Nothing in the type system ties the order list to the vocabulary, but a parity test compares the client's vocabulary, labels and order with the server's, so a source added on one side only fails that test instead of reaching the screen as an empty label.

