
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

should-separate-ui-logic-and-data is passed: `FieldSync` only decides whether a stored value may be written into a control and does so, with no knowledge of records, saving or views. must-unit-test-business-logic is partial: `RecordFieldRefreshTests.swift` covers `load` and `force` on a text field (idle, mid-edit, discarded edit) and `select` by represented value and with no match, but the multi-line text view overloads and the unchanged-value short-circuits have no tests. must-detect-corrupt-data is passed because the policy exists to keep a poll from overwriting an in-progress edit and to keep a refused write from being resent.

