
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`should-separate-ui-logic-and-data` passes because the protocol carries only the decision of who
insets: the pane owns the setting and the fallback path, and the content owns its own
inset when it adopts the protocol. `must-unit-test-business-logic` fails because no test beside
the source exercises the protocol, `applyResolvedSpacing()` or the two conformers;
the one nearby test, `PaneSpacingMigrationTests`, covers only the legacy padding
migration, so the vectors above are derived from the code.

