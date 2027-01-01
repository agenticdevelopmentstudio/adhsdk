
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the view edits choices and reports intents; the file write and the staging are the session's and the model's. `must-unit-test-business-logic` passes: `GitMergeLineModelsTests` covers alignment, fillers, gutters, backgrounds before and after each choice, the result against `resolved` and the colours; `GitMergeViewControllerTests` covers identifiers, navigation and scrolling, the side and base buttons, Save and Cancel, a second show and colouring.
