
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | privacy-and-data |

The adapter sits behind the `SnapshotCache` port and knows nothing about providers, sources or the UI, and the pure parse is separated from the storage I/O, so separation of concerns passes. `local-cache.test.ts` covers all 20 vectors, including `localCache.load`/`save` and the `window` and exception guards, so unit-test coverage passes. Every storage exception is caught deliberately and documented as best-effort, but nothing records that a write was dropped, so explicit error handling is partial. Unavailable storage degrades to the no-cache path, so graceful degradation passes, and the single-slot last-known snapshot with consumer-side staleness from `generatedAt` is a coherent caching strategy. The read gate rejects corrupt top-level shapes but passes array elements unvalidated, so data integrity is partial. The snapshot (error titles, culprits, permalinks) is stored as unencrypted JSON in origin-scoped `localStorage`, which holds no credentials or user PII but is readable by any script on the origin, so secure data storage is partial.

