
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

should-separate-ui-logic-and-data passes: the type only parses, serialises and substitutes; where pairs are stored, and which streams are filtered, belong to its callers. must-unit-test-business-logic passes: `AgenticDeveloperHubSDKCoreTests/TextSubstitutionFilterTests.swift` covers all twenty vectors, including empty-side dropping in `init(pairs:)`, duplicate patterns, literal metacharacters, Unicode text and `Pair` coding. should-return-typed-errors is partial: parse errors are skipped by design, but a regular-expression compile failure is swallowed with `try?` and the input returned with no signal. should-validate-sanitize-escape-in-order passes: every pattern goes through `NSRegularExpression.escapedPattern(for:)` before it joins the expression. must-support-full-unicode passes: matching works over UTF-16 ranges with Unicode letter and number classes for whole words and case-insensitive matching.

