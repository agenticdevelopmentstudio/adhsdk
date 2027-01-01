
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |

**Separation of Concerns**: The `collect()` abstraction decouples fetching (provider API calls) from persistence (storage strategies). Each of `Fetcher`, `Store`, and `collectTelemetry`'s orchestration concerns is isolated behind an interface. Concrete adapters (GlitchTip fetcher, SQLite store, PostHog fetcher) are wired only at the composition root (`server.ts`), allowing tests and deployments to swap implementations without changing the core logic.

**Unit Test Coverage**: `test/telemetry-collect.test.ts` in the status-server package covers all ten conformance vectors (`telemetry-001` to `telemetry-010`): `collect`'s ok:false no-persist rule and `complete` defaulting, `collectTelemetry`'s concurrency, configuration guards, fail-soft handling and the GlitchTip observation, and `emptySnapshot`. The provider fetchers are mocked at the module boundary, so no test touches the network.
