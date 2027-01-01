
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

**Separation of concerns.** The module is one pure parsing function with no React, DOM or I/O. Presentation choices, such as empty-label fallbacks and lowercasing, stay with the calling components.

**Unit test coverage.** `url.test.ts` covers every conformance vector (url-001 to url-014) for `hostOf`, including the fallback, empty-host and port behavior.

**Explicit error handling.** The parse error is caught on purpose and mapped to a documented fallback, so nothing throws. The catch is bare, though: the error is dropped without logging, and the return value cannot tell a caller whether parsing failed (host-of-failure-indistinguishable).

**Graceful degradation.** Unparseable input still produces a usable label (the original string) instead of an exception or a blank, so board rows render when a URL is malformed.

