
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | access-patterns |
| must-reconnect-with-backoff ([adc.guideline.implementing.networking.real-time-communication](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2e317c68-384d-46b8-b3b3-0bcc6602e545)) | passed | access-patterns |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

The feed's job is the live state of one site; the reads are in `site-client.ts`, the stream transport in `../stream`, the cache wiring in `use-managed-sites.ts` and nothing in it renders, so separation of concerns passes. Vitest covers the first paint and the flags, the backoff, every 404 case, the keep-and-catch-up `ready`, the manager cache, and the poll's tail read, but the `site` event's state patch, the 1000-line cap, the file refresh interval, the last-unsubscribe teardown and `useSiteFeed` itself have no test beside the feed, so unit-test coverage is partial. Errors are not swallowed on the first load (they set `error` and retry) but a later refetch that fails other than by 404, and a failed tail or file list on the first load, are dropped by design, so explicit error handling is partial; data reads are ordered by when they began (`data-read-ordering`). The first load retries with a doubling backoff capped at 60 s, the stream reconnects through the browser and the poll path reopens it, a manager's reads go through the query cache, and a missing stream falls back to polling, so retry, reconnection, caching and graceful degradation pass.

