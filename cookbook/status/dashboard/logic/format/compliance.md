
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-use-locale-plural-rules ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-format-with-locale-apis ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The module is pure, import-free and separate from the components that display its output, so should-separate-ui-logic-and-data passes. must-unit-test-business-logic passes: `format.test.ts` has a test for each of vectors format-001 to format-021, covering the short-sha, commit-first-line and pluralization operations. should-return-typed-errors passes because nothing is caught or swallowed; every input of the declared shapes produces a defined string or no result. must-use-locale-plural-rules fails because the pluralization operation applies the English singular/plural rule rather than locale plural categories, and must-format-with-locale-apis fails because the count is rendered with default number conversion rather than a locale-aware number formatter; both follow from the dashboard being English-only.

