
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

**Separation of concerns.** The module holds only aggregation and correlation rules, with no I/O or rendering. The key derivation is owned by the shared canon package, and the staleness rule by the row model.

**Unit test coverage.** The module's test suite covers every status bucket, stale demotion, platform ordering, the no-target, Vercel, Railway and Cloudflare correlation paths, newest-first sorting, terminal selection and failure counting.

**Explicit error handling.** Unparseable clocks in the demotion path are caught by a finite-value guard that fails closed, not by an exception.

**Data integrity.** A single shared key function keeps client and server correlation in agreement. Every deploy is counted in `total`, so demoted and canceled rows are never lost from the count.

**Graceful degradation.** A missing probe interval falls back to the 600 000 ms floor. An endpoint without a deploy target yields empty results rather than a guess.

