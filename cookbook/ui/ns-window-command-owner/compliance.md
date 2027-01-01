
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`should-separate-ui-logic-and-data` passes because the extension does one thing, resolving a
window to the top of its parent chain, and leaves the decision of which command to
run to its callers. `must-unit-test-business-logic` fails because the source has no test
beside it: no test file in the apple packages mentions `commandOwner`,
so the vectors above are derived from the body and doc comment alone.

