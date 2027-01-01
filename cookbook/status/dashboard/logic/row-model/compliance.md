
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The module separates row shaping from rendering (`StatusRow`) and from the server's judgments, so should-separate-ui-logic-and-data passes. must-unit-test-business-logic is partial: `row-model.test.ts` and `row-model.vectors.test.ts` cover vectors row-model-001 to 028 and 033 to 034 (both builders, the adapter, search text, `commitUrlOf`, `rowToText`, `rowsToText`). should-return-typed-errors passes: nothing is caught or swallowed, and no function throws for well-formed input. must-degrade-gracefully passes because the module renders the server's already-expired "unknown" phases as given, so it needs no clock of its own to degrade correctly. must-detect-corrupt-data is partial because clipboard serialization promises aligned columns but does not escape tabs or newlines inside fields. must-make-user-facing-strings-localizable fails because `STATE_LABEL` holds English status words inline.

