
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because the component only declares commands;
the registry performs them and the window decides ownership.
`must-make-user-facing-strings-localizable` fails because the titles are English literals with no
localization. `must-unit-test-business-logic` is `partial`:
`KeyCommands/KeyCommandsPanelHierarchyTests.swift` covers the panel outline,
and `ConversationsWindow/ConversationsKeyCommandsConformanceTests.swift`
covers every vector by id. Skipped: conversations-key-commands-009
(confines-to-ui-thread), because the component is `@MainActor` and a use from
another thread is rejected at build time. The run-for-real halves of
conversations-key-commands-005 (the selection moves by -1 and +1) and
conversations-key-commands-008 (a controller that accepts reports taken) need
a key window and skip themselves where the test runner cannot make one.
