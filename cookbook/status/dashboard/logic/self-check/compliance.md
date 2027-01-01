
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

The module passes should-separate-ui-logic-and-data: it holds only the derivation from report to view, with rendering in `SelfCheckBanner.tsx` and fetching in the integrations hook. `self-check.test.ts` covers the loading null, the all-ok null, warn and error missing env with dedupe, the cron exclusion, the correlated collapse and a lone warning, so must-unit-test-business-logic passes; the empty-array and ok-state-with-missing-env paths are untested but follow directly from the filter. The tests are small, deterministic and independent, each built from the `check` and `report` fixture factories, so properties-of-good-tests passes. should-return-typed-errors passes because the function is total over its typed input and has no error path to swallow; a malformed report is a typed caller precondition.

