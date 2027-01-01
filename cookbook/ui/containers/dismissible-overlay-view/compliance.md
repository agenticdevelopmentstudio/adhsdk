
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`must-support-keyboard-and-switch-control` passes because Escape, Return, and keypad Enter all
dismiss the overlay without requiring it to become first responder (see
`escape-return-dismissal`). `must-trap-focus-in-modals` is `partial`: the overlay
manages dismissal focus-independently, but the open question on
`keyboard-focus-containment` is unresolved in source — nothing traps
Tab focus to the overlay's own content. `must-fully-support-screen-readers` fails
because the source sets no accessibility label describing the overlay's
presence or dismissal affordance and posts no VoiceOver notification when
it appears or disappears (see "Label requirements" and "Announce state
changes" under Accessibility). `must-respect-reduced-motion` passes
because the only animation is an opacity fade (see Accessibility Options).
`must-support-platform-theming` passes because the backdrop's appearance comes entirely
from a system `NSVisualEffectView.Material` value, not a raw color this
view chooses itself.

`should-separate-ui-logic-and-data` passes because the view owns only the backdrop, the dismissal gestures and the fade, and hands the owner two hooks (`willDismiss()` and `onDismissed`) rather than reaching into host state; subclasses such as `ConversationFocusOverlay` supply the content. `must-unit-test-business-logic` is `partial`: no test file targets `DismissibleOverlayView` by name, but `Chat/ConversationFocusTests.swift` drives it through its subclass `ConversationFocusOverlay` (`testEscapeDismissesTheOverlay`, `testReturnDismissesTheOverlay`, `testAnOrdinaryKeyLeavesTheOverlayUp`, `testAPressThatNoControlTookDismissesTheOverlay`, `testTheOverlayIsDrawnBeforeItStartsToFadeIn`), so key and mouse dismissal and the draw-before-fade rule are pinned; nothing tests the `onDismissed` and `willDismiss()` ordering, double-dismissal, or the fade duration.

