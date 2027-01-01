
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data passes: the protocol is a pure wire declaration kept apart from any daemon's own surface and from the client. must-unit-test-business-logic is partial: `BillingXPCProtocolConformanceTests` names all eleven vectors and skips each one. They describe how a daemon that implements the protocol replies, and no implementing daemon is in this package; a fake would only assert its own code. `BillingXPCClientTests` covers the client's reading of these reply conventions.

