
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | performance |

The hook handles only scheduling and query selection. What each dataset fetches and how it reports failure stays with the query that owns it, so separation of concerns passes. The conformance vectors are covered in `use-refresh-all.dom.test.tsx`, including the timer lifecycle and both exclusion rules, so unit test coverage passes. Error handling passes because failures are not swallowed: react-query records each refetch failure on its own query, where observers read it, and the discarded aggregate promise always resolves. Resource efficiency is partial. The live exclusion and the disabled gate deliberately avoid duplicate provider polls, but the timer keeps running in hidden tabs, each mount runs its own timer, and cached queries with no observer are still refetched.

