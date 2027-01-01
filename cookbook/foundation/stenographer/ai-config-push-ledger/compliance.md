
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because the type only records and diffs ids; sending the push and deciding when it landed stay with the host. `must-unit-test-business-logic` passes: `AIConfigPushLedgerTests` (`AIConfigPushLedgerTests.swift`) covers the first push, a dropped configuration, an unresolved configuration, a removal, key independence, malformed-id skipping, ordering, the stored format, a nil `removedConfigIds` and configs winning over removals. `AIConfigPushLedgerTests` covers the first push, a dropped configuration, an unresolved configuration, a removal and key independence; malformed-id skipping, ordering, the stored format and a nil `removedConfigIds` have no test. `should-make-operations-safe-to-repeat` passes because recording the same landed sync twice leaves the same stored set.

