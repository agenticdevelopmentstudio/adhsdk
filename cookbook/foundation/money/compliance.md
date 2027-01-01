
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because the type only represents and combines amounts; formatting, parsing, rounding to increments and per-currency bucketing live in the sibling money specs. `must-unit-test-business-logic` passes because `AgenticDeveloperHubSDKCoreTests/MoneyTests.swift` covers the seconds-to-amount arithmetic including rounding, sign and zero guards, summing, subtraction, ordering and the same-currency test.

