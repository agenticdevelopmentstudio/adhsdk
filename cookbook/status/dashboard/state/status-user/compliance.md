
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | security |

**should-separate-ui-logic-and-data** passes. The adapter only reshapes the result, and fetch and cache semantics live in one query function in `header-auth.ts`.

**must-unit-test-business-logic** is partial. `header-auth.test.ts` covers `fetchStatusUser` for 200 with a user, 200 with null, 500 and a network failure. `use-status-user.dom.test.tsx` covers use-status-user-001 to 013, including the adapter and the query options (retry, stale time, keeping cached data). Coverage is partial because use-status-user-014 (client-only module) is skipped: jsdom cannot host a server component boundary.

**should-return-typed-errors** passes. Non-OK responses throw with the HTTP status, and network errors propagate instead of turning into a sign-out. The adapter's choice not to expose the error is a documented projection, not a swallowed failure.

**should-retry-transient-failures** and **must-degrade-gracefully** pass. Transient failures retry 3 times with backoff while the last-known session keeps being shown.

**must-leave-consistent-state-on-timeout** fails. The request has no timeout or abort signal, so a hung `/auth/me` stays pending indefinitely.

**must-use-platform-secure-storage** passes. The credential is an httpOnly cookie that the client never reads, and the user record is held only in memory.

