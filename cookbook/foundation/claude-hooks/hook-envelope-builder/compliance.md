
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | security |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | passed | security |

Separation of concerns is partial: one file holds the event builder, the context builder, the wire parser and the cache, though each is a distinct type or function with its own comment. Unit-test coverage is partial: `HookEnvelopeBuilderConformanceTests.swift` covers 31 of 35 vectors. builder-027, builder-028, builder-029 and builder-030 are skipped because `HookEnvCache` has no injectable resolver and keeps its maps private, so resolution counts and eviction cannot be observed (builder-030 also needs more than three real seconds). builder-031 is tested for no-crash only. The caching strategy and resource efficiency are passed: the cache bounds a process-table scan to once per three seconds per key and is size-checked. Graceful degradation is passed because every lookup failure leaves a built event with fields absent rather than an error. Input sanitization is partial because the wire parser is lenient but the unchecked `ppid` conversion is the open question on `ppid-range`. Token lifecycle is passed because the token is recovered per event, used only for the account lookup and never stored in the event.

