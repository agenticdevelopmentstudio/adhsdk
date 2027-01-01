
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

The contract keeps the SDK free of any knowledge of what arrives: the types are data, the host supplies the input and acts on the outcome, so separation of concerns passes. Unit tests for every case of the contract are named in the design's Cases table but are not written yet (the source file holds only `TriggerInput`), so coverage is partial. A `before` run has a bounded wait, an interrupt at the deadline and an expiry of the approvals in the turn, so timeout handling passes. Every failure is a returned case (`skipped`, `failed`, `timedOut`) and none is swallowed, so explicit error handling passes. The one gap, what `TriggerDecision.text` holds, is the open question on `trigger-decision-text`.

