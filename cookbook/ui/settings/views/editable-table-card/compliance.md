
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data is partial: the card keeps storage, sorting and add/remove policy with the owner through callbacks, but it also parses typed day, time, duration and money text and manages edit deferral in one large view. must-unit-test-business-logic is partial: `EditableTableCardTests.swift`, `EditableTableCardTypedEditTests.swift`, `EditableTableCardUpdateTests.swift` and `EditableTableCardFooterTests.swift` cover columns, sorting, rows, toggles, edits, held reloads, binding to rows and columns, typed edits and rejections, row updates, selection, recycling and footer controls; indicator accessibility labels, the locale and time zone reload and the mismatched cell are not tested.

