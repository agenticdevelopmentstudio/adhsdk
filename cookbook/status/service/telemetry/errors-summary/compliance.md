
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The function holds one rule and nothing else: it takes no storage, network or clock, so
`should-separate-ui-logic-and-data` passes. `telemetry-errors-summary.test.ts` covers the split, the ordering and
cap, the unjudged row and the empty case, so `must-unit-test-business-logic` is partial: vectors 5 to 10 are
read from the source and have no test, and the falsy-count path has none either.

