
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

must-support-keyboard-and-switch-control is failed because `TabButton`/`TabItemHostView` have no
key-view-loop or `keyDown` wiring (see Accessibility).
must-fully-support-screen-readers is partial: it holds for `.title` tabs, where
`TabButton` sets a real accessibility role, title, value, and a republished
close-button child, but no accessibility notification is posted for a
programmatic active-tab change — a fallback activation, or the sibling-selection
update across an edge's other tabs (see Accessibility). should-store-in-platform-resource-files
is failed because the close button's "Close Tab" accessibility description is
a hardcoded English literal (see Localization). `@MainActor` confinement, the
single-active-tab invariant, and the color-only selection cue are true of the
source (see Behavioral Requirements and Accessibility Options) but are not
compliance-catalog checks, so they are not listed here.

`should-separate-ui-logic-and-data` passes because `MultiTabbedViewController` only arranges the edge-docked tab groups and their visibility; tab content, persistence and window chrome come from callers. `must-unit-test-business-logic` is `partial`: `MultiTabbed/MultiTabbedActiveTabTests.swift`, `MultiTabbedHostedItemTests.swift`, `TabCardStackTests.swift`, `TabBarAccessibilityTests.swift` and `TabBarStartInsetTests.swift` cover it, but not every edge-docking vector.

