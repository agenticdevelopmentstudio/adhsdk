
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because the type only carries a row and folds `kind` into two derived flags; extraction, filtering, paging and rendering stay in the daemon and the window. `must-unit-test-business-logic` is partial because `ConversationEntryDTOConformanceTests` (`AgenticDeveloperHubSDKCoreTests/Stenographer/ConversationEntryDTOConformanceTests.swift`) tests vectors 001 to 008 and 011; vector 009 is skipped there (the daemon builds the ids; covered by `ConversationFeedTests`) and vector 010 is skipped (`ConversationExtractor` lives in the daemon target, not Core). `must-degrade-gracefully` passes because a missing `termProgram` from an older daemon decodes to the empty string instead of failing the feed.

