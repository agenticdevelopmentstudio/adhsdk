
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because the type holds only visibility rules: it draws nothing, stores nothing and performs no I/O, and leaves rendering to each platform's views. `must-unit-test-business-logic` passes: `AccountDisplayTests` (`Accounts/AccountDisplayTests.swift`) asserts all fourteen vectors, including the `@MainActor` account-based initializer, the `restoringText` value and an empty-string message. `must-make-user-facing-strings-localizable` fails because `restoringText` is an English literal with no localization lookup.

