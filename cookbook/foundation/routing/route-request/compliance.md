
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because the type holds a request and bounds its paging and timestamp inputs; routing, SQL and HTTP transport belong to callers. `must-unit-test-business-logic` passes: `RouteRequestTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Routing/RouteRequestTests.swift`) covers all 34 vectors, including the SQLite negative-limit regression and the derived initializer, rejection, static normalizer, equality and purity vectors. `should-validate-sanitize-escape-in-order` is partial because paging and timestamp inputs are bounded or rejected, while a ceiling below 1 escapes the bound (the open question on `ceiling-below-one`) and the other accessors return raw strings. `should-return-typed-errors` passes because a malformed timestamp is a typed failure with a message naming the parameter. `must-make-user-facing-strings-localizable` fails because the rejection message is an inline English literal; it is an API error text and the source offers no localization path.

