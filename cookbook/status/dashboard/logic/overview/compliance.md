
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

**Separation of concerns.** The module holds only presentation projections; derivation stays on the server and row construction in a separate module.

**Unit test coverage.** Every conformance vector has a passing test: the wire-indicator translation map, the activity-window caption, the headline operation and the still-unresolved operation, plus a purity check across the three functions.

**Explicit error handling.** Nothing throws, but invalid window bounds are not guarded: an invalid bound yields a `"NaNh"` caption.

**Data integrity.** The wire-indicator map's keys are pinned to the server's indicator union by a parity test, and no verdict is duplicated on the client.

