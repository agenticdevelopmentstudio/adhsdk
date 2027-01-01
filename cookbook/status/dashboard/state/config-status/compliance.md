
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |

The hook separates fetching (two private query hooks), classification (the engine plus the app's paused fold in `lib/config-status`) and model assembly (the pure `buildStatus`), and keeps the roster query private so there is one access point. Every conformance vector (config-status-001 to 017) has a passing test in `use-config-status.dom.test.tsx`, including `enabled: false`, `refetch`, `invalidateConfigQueries`, the paused fold through this hook and the per-platform tally. Error handling is explicit for a single failure, but when both queries fail only the roster error is returned, and a malformed classification body is cast rather than validated and throws during render, hence partial. Caching uses shared react-query keys, a joint invalidation helper, and the server's 30-second cache instead of a polling interval.

