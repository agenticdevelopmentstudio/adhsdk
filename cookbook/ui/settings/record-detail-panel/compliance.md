
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data is passed: the panel holds a record, keeps a title and reports edits, and leaves persistence to the owner through the save callback. must-unit-test-business-logic is partial: `RecordFieldRefreshTests.swift` has `commitReportsOnlyAnEditThatChangesTheRecord` and `adoptRetitlesWithoutSaving`, which cover commit and adopt, but `focusName` and the default absent name field have no tests.

