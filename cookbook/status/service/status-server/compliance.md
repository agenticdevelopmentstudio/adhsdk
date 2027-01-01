
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | reliability |
| should-emit-health-metrics ([adc.guideline.implementing.observability.logging](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0f0c1da3-1c53-417b-890d-0259d7513c65)) | passed | reliability |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |
| should-use-consistent-rest ([adc.guideline.implementing.networking.api-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49399746-a81f-4163-8b07-0cfa11d87c2e)) | passed | access-patterns |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | access-patterns |

Separation of concerns: The server is composed of modular route handlers (authRoutes, usersRoutes, reads, etc.) that are injected into `createApp`, separating business logic (each route module) from infrastructure (middleware, CORS, error handling, auth seam). Storage is an abstract interface (port), decoupling data access from the HTTP layer. The scheduler is a separate concern, injected as optional dependency and used only by specific routes (stream, health).

Unit test coverage: `test/scheduler.test.ts` covers single-flight, grid re-anchoring, the manual flag, coalescing, watchdog self-heal and staleness; `test/health.int.test.ts`, `test/status-summary.int.test.ts` and `test/body-limit.int.test.ts` cover the public routes, the summary rollup, caching, the stampede guard, CORS and the 413 cap. `isAllowedOrigin` and `isPublicPath` are module-private and exercised only through the app.

Timeout handling: The scheduler implements a hard timeout (cycleTimeoutMs) on each cycle via a watchdog timer. If a cycle exceeds the timeout, the watchdog releases the single-flight lock and logs an error, preventing the process from wedging. It does not cancel the abandoned cycle, and a late resolution still advances `lastCycleAt`, hence partial. Long-running network operations (fetch within the cycle callback) are subject to the cycle timeout, not managed independently by the server.

Error recovery: The scheduler catches all cycle errors (try/catch inside tick) and logs them; errors do not crash the process or stop future ticks. Failed cycles do not advance `lastCycleAt` (an abandoned cycle that later resolves does, contrary to its doc comment), so `/health` can detect that the last-completed timestamp is stale. The watchdog timer prevents a single hung await from breaking the loop.

Health observability: The server exposes `/health` with status and `lastCycleAt` timestamp, providing visibility into whether the monitoring loop is running and keeping up. Stale detection via `cycleStale()` signals when the loop is wedged. Errors are logged to console (see Logging section).

Caching strategy: The `/public/status-summary` endpoint uses a 30-second cache with single-flight pattern. Cache invalidation is time-based (TTL); the next `buildStatusSummary` call happens automatically after 30 seconds. `createApp` never passes `fresh`, so there is no explicit invalidation; a failed build is not cached.

API design conventions: The server follows REST conventions: GET for reads (`/health`, `/version`, `/public/status-summary`), POST/PATCH/DELETE for mutations, standard HTTP status codes (200 for success, 503 for service unavailable, 413 for payload too large, 500 for server error). The OpenAPI spec is served at `GET /doc`, behind the auth seam.

Error response handling: All HTTP errors are returned in the format `{error: {message: "..."}}` with appropriate status codes. Non-HTTP exceptions are logged and returned as 500 with message `Internal Server Error`; a failed auth resolution is 401 `Unauthorized`. The caller is responsible for parsing error responses and deciding whether to retry (e.g., 503 from `/health` indicates staleness, not a client error).

