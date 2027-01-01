
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because the type builds response values only; sending them is the daemon's HTTP layer. `must-unit-test-business-logic` passes: every vector (001 to 012) has a test in `RouteResponseTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Routing/RouteResponseTests.swift`). `must-handle-documented-error-codes` passes because every error response has one JSON shape, `error`, built through the encoder. `should-return-typed-errors` is partial because the encoding failure is swallowed into `{}` by design without a log or signal. `must-make-user-facing-strings-localizable` fails because the default not-found message is an inline English literal; it is an API error text and the source offers no localization path.

