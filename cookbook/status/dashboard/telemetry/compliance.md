
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |

**Separation of concerns.** The DTOs have no runtime dependencies, the ports are pure interfaces, the adapters each own one backend, and the composition root is the only place that picks adapters.

**Unit test coverage.** Partial: `telemetry.test.ts` covers 14 of the 15 vectors (`emptySnapshot`, `parseSnapshot`, the `localCache` guards, both sources and the composition root). `telemetry-015` is skipped: the `Fetcher` and `Store` ports are server-side only, and no status-web module consumes a `FetchResult`, so there is nothing to run.

**Explicit error handling.** Partial: the sources turn non-2xx responses into named `Error`s, and the cache turns every failure into `null` or a no-op. However, `localCache.save` drops write failures with no signal, which the source documents as intended.

**Graceful degradation.** The cached snapshot covers the gap before the first poll and during a brief outage, and the SSR guard keeps server render safe.

**Data integrity.** Partial: stored snapshots pass a top-level shape gate, but source responses are cast without validation, and the web and server copies of the DTOs have no mechanism keeping them in sync. Both are recorded as open questions under Behavioral Requirements.

**Caching strategy.** A single versioned key holds the latest snapshot. Every successful read overwrites it, and live data always takes precedence over the cache.

