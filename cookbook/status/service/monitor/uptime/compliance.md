
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

`must-unit-test-business-logic` is `passed`: `test/uptime-tone.test.ts` carries one test per conformance vector 001-012, 014 and 015 against this file's `uptimePercent`, `dayStatus` and `overallUptimePercent`, and vector 013 is the `/uptime` route test in `test/reads.int.test.ts`, titled with its id. `should-separate-ui-logic-and-data` passes: this file does exactly one thing — turn already-aggregated check counts into a percentage and a verdict, and average per-service percentages into one number — delegating nothing to, and duplicating nothing from, its sibling `health.ts` beyond importing the `HealthStatus` type it returns. `should-return-typed-errors` passes: the one arithmetic hazard the module could hit, dividing by a zero or negative `total`, is explicitly guarded by the `c.total <= 0` check in `uptimePercent` before any division runs; no other branch in the file can divide, throw, or reject. `must-detect-corrupt-data` passes: every returned percentage is deterministically derived from its input with no mutation of the caller's `Counts` or `services` objects, and the same input always produces the same rounded output.

