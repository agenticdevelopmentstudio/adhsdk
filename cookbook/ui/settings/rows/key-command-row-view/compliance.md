
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The `passed` rows rest on source facts that are unconditional: the row is
`@MainActor`-isolated throughout, composes native `NSSwitch`/AppKit
controls per platform HIG, sets accessibility identifiers on the capture
field and toggle, and keeps business logic (edit/commit/toggle state) out
of its own presentation code, delegating persistence to the registry. The
`partial` rows rest on the Accessibility section's gaps: the
toggle is labeled via `setAccessibilityTitleUIElement`, but the capture
field has only an accessibility identifier and no accessibility label, and
no state change posts an `NSAccessibility` announcement, so screen-reader
support, keyboard/focus behavior around the capture field, and label
completeness are not fully implemented. `must-make-user-facing-strings-localizable` is `failed`
because every user-facing string
this file introduces is a Swift literal with no localization mechanism, as
the Localization section states.

`must-unit-test-business-logic` is `partial` because `KeyCommandBehaviourTests.swift` builds `KeyCommandRowView` rows against a registry and asserts on recording over a shipped-off command (it switches on), the switch refusing to re-enable a taken chord, and the recorder's Shift-Tab behavior, and `KeyCommandsPanelHierarchyTests.swift` asserts on the rows' place in the panel; there is no dedicated `KeyCommandRowViewTests` file and layout and reset paths are not asserted.

