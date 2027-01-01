
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-separate-ui-logic-and-data is passed: the row only renders a model and reports stop, the clock is injected and scheduling lives in the separate ticker. must-unit-test-business-logic is passed: `LiveTimerRowViewTests.swift` covers title and subtitle, hidden subtitle, the clock, a backwards clock, update, stop, identifiers, ticker delivery and idempotent start, and origin tooltips.

