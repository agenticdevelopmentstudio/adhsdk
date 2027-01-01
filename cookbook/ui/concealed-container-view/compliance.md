
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`should-separate-ui-logic-and-data` passes because the container owns only concealment: when to reveal is the owner's, what to draw is the contents', and the scripting walk is another framework's, reached through the marker protocol. `must-unit-test-business-logic` fails because no test in the repository references the container; its consumers are the scripting window commands, the private words editor and the private terminal view controller.

