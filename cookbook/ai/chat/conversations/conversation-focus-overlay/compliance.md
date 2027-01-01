
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because the overlay owns only the conversation
(the poll, the narrowed session and the Return rule) and leaves backdrop,
fade and dismissal to the dismissible overlay and rows to the transcript
view. `must-support-keyboard-and-switch-control` passes because the composer takes the focus on
presentation and Escape closes from anywhere. `must-fully-support-screen-readers` is
partial because the source sets an accessibility identifier but no label and
posts no notification when the overlay appears or disappears.

`must-unit-test-business-logic` is `partial`. `Chat/ConversationFocusTests.swift` drives
the overlay through the Conversations feed, and
`ConversationsWindow/ConversationFocusOverlayConformanceTests.swift` builds the
overlay directly and covers every vector (001 to 018) by id. Skipped:
conversation-focus-019 (confines-to-ui-thread), because the overlay is
`@MainActor` and a use from another thread is rejected at build time, so there
is no runtime behavior to observe.
