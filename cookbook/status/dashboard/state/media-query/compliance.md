
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |

The hook isolates viewport measurement from the components that consume it, returning only a boolean, so layout components hold no media-query plumbing. `use-media-query.dom.test.tsx` covers vectors media-query-001 to media-query-010 against a controllable media-query stub (initial and server values, mount sync, change delivery, cleanup, query-change resubscription, stable query, stale value, missing environment). Partial: media-query-011 (client-only module boundary) is skipped because jsdom cannot exercise a server-components bundler boundary. The hook swallows no errors; a missing API surfaces as a thrown exception. Its work is a single synchronous query evaluation per mount or query change plus an event callback, which does not block the main thread.

