
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |

should-separate-ui-logic-and-data passes: the file holds a value type, a constant list and one lookup; running-app lookup and activation live in `BringTerminalToFrontStrategy` and `WindowActivationTester`. must-unit-test-business-logic passes: every vector is covered. Vectors 001 to 006 and 008 to 014 are asserted in `KnownTerminalsConformanceTests.swift` (`Tests/AgenticDeveloperHubSDKCoreTests/Terminal/`), and vector 007 by `testAppMatchesAgentOrTerminalByPrefix`.
