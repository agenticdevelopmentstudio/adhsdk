
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-separate-ui-logic-and-data passes: the model owns cached state, polling and write sequencing and is written against the service interface, so transport, storage and presentation are elsewhere. must-unit-test-business-logic passes: `BillingModelTests` and `BillingModelAssignmentTests` in `AgenticDeveloperHubSDKCoreTests/Billing` cover refresh, sticky failure, refusals, consumer-aware polling, quiet polls, the write-versus-refresh race, assignment, timers, backfill and date parsing.

