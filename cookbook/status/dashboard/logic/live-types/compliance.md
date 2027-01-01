
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

The module holds only the wire contract, with transport, selection and rendering in other modules, so should-separate-ui-logic-and-data passes. must-unit-test-business-logic is partial: live-types-001, 002, 003, 007 and 008 have passing tests, while live-types-004, 005, 006 and 009 are skipped because they are compile-time facts (type assignability and the client/server parity guard in `read-types-parity.test.ts`) that vitest cannot exercise at runtime; `tsc` enforces them. must-detect-corrupt-data is partial because the parity guard is a typecheck, and no runtime check rejects a mismatched payload. must-degrade-gracefully passes: the server always sends every snapshot field and the freshness verdict, and consumers read the verdict rather than derive it.
