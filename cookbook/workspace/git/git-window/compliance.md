
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the feature owns windows and the highlighter, the controller only routes between views it does not implement, and the views keep their own logic. `must-unit-test-business-logic` passes: `GitWindowFeatureTests` covers canonical keys, one window per key and the refusal of a non-repository, and `BranchControllerTests` the branch card's command; the views and the model have their own suites.
