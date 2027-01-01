
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

should-separate-ui-logic-and-data passes: the enum holds the wire shapes, shared numbers and the resolver; answering requests lives in `TerminalChatDirectoryToolSource` and running commands in `TerminalChatSession`. must-unit-test-business-logic passes: every vector (001 to 012, 021, 024 and 025) is covered by `TerminalChatControlConformanceTests.swift` (`Tests/AgenticDeveloperHubSDKCoreTests/Terminal/`). should-collect-only-what-is-needed passes: the protocol carries only the fields each action needs, and the listing conceals the project and directory as the terminal does.

