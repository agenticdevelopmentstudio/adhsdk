
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-separate-ui-logic-and-data passes: the cache owns only history merging and cursor bookkeeping; eviction and locking are delegated to the shared LRU cache and the read to the persistence protocol. must-unit-test-business-logic passes: `Tests/AgenticDeveloperHubSDKCoreTests/Billing/BillingActivityCacheConformanceTests.swift` covers all eight vectors (the merge rules, cursor advance, `forget` and the capacity bound).

