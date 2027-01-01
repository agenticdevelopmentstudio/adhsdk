
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-separate-ui-logic-and-data passes: derivation is pure; clocks, parsing and splitting are shared utilities and the caller supplies `now`. must-unit-test-business-logic passes: `BillingDerivationTests` covers splitting, the cutoff boundary, sleep, open and closed final runs, lead-in, out-of-order, unparseable and malformed inputs, and fractional stamps.

