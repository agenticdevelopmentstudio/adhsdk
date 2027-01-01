
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

**Separation of concerns.** The module owns only the display taxonomy. Status colors come from `colors.ts`, the status vocabulary comes from `deploy-status.ts`, and components only render the results.

**Unit test coverage.** `deploy-display.test.ts` covers every conformance vector (deploy-display-001 to deploy-display-025): glyphs, colors, labels, short labels and deploy-status color and label, including the fallbacks.

**Explicit error handling.** Unknown inputs take explicit, defined fallbacks and never throw. However, the plain-object lookups let inherited keys return a non-string value, as described in the React/Web platform note.

**Graceful degradation.** A platform or status the module does not know still renders with a neutral glyph, color and label instead of failing.

