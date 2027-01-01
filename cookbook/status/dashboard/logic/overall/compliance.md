
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

should-separate-ui-logic-and-data passes: the rollup is a pure, framework-free function in `src/lib`, apart from the components that display status and from the fetch code that loads `StatusResponse`. must-unit-test-business-logic passes: `overall.test.ts` checks each of the four return values, including the all-down boundary. should-return-typed-errors passes because the function has no failure path to hide: it neither catches nor throws, and a malformed argument that gets past the type system fails loudly with a `TypeError`. The client copy duplicates the server's `monitor/overall.ts` without the server's `publicOverall` step. That is recorded under Design Decisions and Edge Cases and is not a compliance failure.

