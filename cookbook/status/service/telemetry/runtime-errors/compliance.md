
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-define-retention-period ([adc.guideline.implementing.data.data-retention-and-deletion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6d8ae093-8610-468b-932a-be2fb19eb260)) | passed | Privacy and Data |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes because the rules take no network or SQL. `must-unit-test-business-logic` passes: `runtime-errors.test.ts` covers entry building, grouping, shape, ordering, the cap and the stale-read dating, and every vector 1 to 26 has its own test titled with its id. `must-define-retention-period` passes because each save replaces the snapshot, so only the last 24-hour window persists. `must-detect-corrupt-data` is partial: the loader reads groups and the last read in two calls while the store saves them in one transaction, which is the open question on `report-load-consistency`.

