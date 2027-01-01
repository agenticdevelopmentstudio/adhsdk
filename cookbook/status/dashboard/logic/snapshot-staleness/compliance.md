
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| should-emit-health-metrics ([adc.guideline.implementing.observability.logging](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0f0c1da3-1c53-417b-890d-0259d7513c65)) | partial | reliability |

**Separation of concerns.** The module holds only the rule and its thresholds, with no React, I/O or rendering; the banner and hook apply it.

**Unit test coverage.** `snapshot-staleness.test.ts` covers the floor and scaling of `snapshotStaleMs`, the missing-input, fresh, stale, very-stale, interval-scaling, NaN and negative-lag paths of `snapshotFreshness`.

**Explicit error handling.** Unparseable dates are handled by a deliberate negated comparison documented in the source, never by an exception.

**Graceful degradation.** An older backend with no `probeIntervalMs`, or a monitor with no probes, degrades to the floor window or to no banner rather than a false alarm.

**Health observability.** Partial: the rule surfaces data freshness to the user, but by design it fails open on unparseable or `NaN` inputs, so a malformed snapshot produces no staleness signal; cycle-completion health is left to the backend's `/health`.

