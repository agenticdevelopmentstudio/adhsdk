
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |

`should-separate-ui-logic-and-data` passes: the module only judges data it is handed and takes the clock as an argument, leaving probing, persistence, routing and rendering to other files. `must-unit-test-business-logic` passes: `live-view.test.ts` covers every exported function and its boundaries; only the final `down` fallback and the empty-environment mapping are traced directly to source. `properties-of-good-tests` passes: the tests use fixed timestamps and explicit `nowMs`, no real timers, and one concern per `it`. `should-fail-gracefully-in-production-loudly-in-debug` passes: every malformed date has a defined result and no function throws.

`must-make-user-facing-strings-localizable` is partial: the module builds the English `detail` text (`"down"`, `"HTTP <statusCode>"`) with no localization mechanism; the other strings are enum values, not text.
