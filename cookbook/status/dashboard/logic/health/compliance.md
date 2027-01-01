
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| should-emit-health-metrics ([adc.guideline.implementing.observability.logging](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0f0c1da3-1c53-417b-890d-0259d7513c65)) | passed | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

**Separation of concerns.** The module holds only the classification rule and its thresholds. Fetching, timing, body capping and error-message wording live in the status-server probe.

**Unit test coverage.** `health.test.ts` covers the constants, every branch of `classify` (2xx, expected-status match, non-match, health body ok, not ok, non-JSON and unknown shape, marker present, missing and absent) and the latency threshold on both sides.

**Explicit error handling.** Partial. The `JSON.parse` failure is caught and deliberately discarded with a documented comment, and the caller always receives a verdict. There is no signal to tell "body was HTML" apart from "body was healthy".

**Health observability.** The module defines the three-valued verdict the dashboard shows for every endpoint, and it separates slow (degraded) from broken (down).

**Data integrity.** Partial. The numeric inputs are not validated, so a `NaN` latency classifies as healthy. The web copy is also kept identical to the server copy only by convention, with no parity test.

