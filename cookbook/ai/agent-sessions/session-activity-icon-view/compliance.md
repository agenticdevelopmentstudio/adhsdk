
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | failed | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

`must-fully-support-screen-readers` is `passed` because `describeState()` unconditionally
sets a meaningful accessibility label for every state (see
**state-based-label-and-tooltip**). `must-meet-wcag-aa-contrast` is `partial` because
the tint's contrast against a session row's background cannot be computed
from this file alone (see **theme-owned-tint-contrast** and its Design Decision).
`must-respect-reduced-motion` is `failed` because no code path here checks a Reduce
Motion signal before starting the spin or pulse animation (see
Accessibility Options → Reduce Motion). `must-make-user-facing-strings-localizable` is `failed`
because the four accessibility label/tooltip strings are plain `String`
literals with no localization key (see Localization).

`should-separate-ui-logic-and-data` passes because `SessionWatcherActivityIconView` only draws and animates one glyph for a state it is handed; it reads no session data, performs no I/O and owns no layout beyond its own bounds. `must-unit-test-business-logic` is partial: `SessionWatcherActivityIconViewTests.swift` has a test for each of the 23 conformance vectors except three, which a unit test cannot exercise: session-activity-icon-view-008 (the source looks its symbol up with `NSImage(systemSymbolName:)` and exposes no seam to make that fail), -018 (it needs a second display with another pixel density) and -023 (`init(coder:)` is a `fatalError`, which ends the test process).

