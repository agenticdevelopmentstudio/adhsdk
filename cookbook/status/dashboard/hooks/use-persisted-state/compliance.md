
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | privacy-and-data |

**Separation of Concerns**: The hook knows nothing about what it stores. Shape validation lives in the caller's `decode`, serialisation in `encode`, and the meaning of each setting in the source-filter state and the overview tab.

**Unit Test Coverage**: `use-persisted-state.dom.test.tsx` has one passing test for each of the 22 conformance vectors, including the bad-JSON, blocked-storage, write-failure, functional-update, key-change and decode-once paths.

**Explicit Error Handling**: Every failure on read and write is caught and ignored by design, with a comment on each; none is surfaced or logged, so a setting that cannot be saved looks identical to one that can. That is deliberate and documented, but not explicit to the caller.

**Graceful Degradation**: With storage blocked or corrupt the hook keeps working in memory at the default, so the dashboard's gear settings still function for the session.

**Secure Data Storage**: Values are written as plain JSON to origin-shared local storage with no encryption. That is acceptable for the reader preferences the dashboard stores, and nothing in the module stops a future caller from persisting sensitive data.

