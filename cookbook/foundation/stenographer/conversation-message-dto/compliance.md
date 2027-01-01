
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | passed | Access Patterns |

should-separate-ui-logic-and-data passes: the file holds shapes, one pure fold and one error; reading the transcript is the daemon's `ConversationStore`. must-unit-test-business-logic is partial: `ConversationMessageDTOConformanceTests` (`AgenticDeveloperHubSDKCoreTests/Stenographer/ConversationMessageDTOConformanceTests.swift`) tests vectors 001 to 006, 014 and 015; vectors 007 to 013 are skipped there because they need the daemon's `ConversationStore` and are covered by `ConversationMessagesTests`. must-paginate-collection-endpoints passes: the page carries `nextAfterId` and `isComplete`, and the cursor is exact across shared timestamps.

