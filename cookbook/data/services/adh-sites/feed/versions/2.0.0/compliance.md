
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | partial | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | partial | best-practices |
| [adc.check.access-patterns.retry-with-backoff](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/bcb17bfe-d2d6-53f3-b2af-06b7eea3da61) | passed | access-patterns |
| [adc.check.access-patterns.reconnection-strategy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9200a653-2bfd-5ea2-adbe-758243dc9228) | passed | access-patterns |
| [adc.check.performance.caching-strategy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3b773606-ab90-5e7d-8e96-093777dcf070) | passed | performance |
| [adc.check.reliability.graceful-degradation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9a57e6ff-2e53-5163-8cce-6783d44f6b9f) | passed | reliability |

The feed's job is the live state of one site; the reads are in `site-client.ts`, the stream transport in `../stream`, the cache wiring in `use-managed-sites.ts` and nothing in it renders, so separation of concerns passes. Vitest covers the first paint and the flags, the backoff, every 404 case, the keep-and-catch-up `ready`, the manager cache, and the poll's tail read, but the `site` event's state patch, the 1000-line cap, the file refresh interval, the last-unsubscribe teardown and `useSiteFeed` itself have no test beside the feed, so unit-test coverage is partial. Errors are not swallowed on the first load (they set `error` and retry) but a later refetch that fails other than by 404, and a failed tail or file list on the first load, are dropped by design, so explicit error handling is partial; data reads are ordered by when they began (`data-read-ordering`). The first load retries with a doubling backoff capped at 60 s, the stream reconnects through the browser and the poll path reopens it, a manager's reads go through the query cache, and a missing stream falls back to polling, so retry, reconnection, caching and graceful degradation pass.

