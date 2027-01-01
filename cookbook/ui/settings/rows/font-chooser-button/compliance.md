
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The `should-search-sdk-before-custom-control` and `platform-design-languages` checks pass
because the component defers to macOS's own `NSFontPanel` rather than
building a second font browser (per the source's own doc comment,
`native-controls`). `must-support-keyboard-and-switch-control` and `must-fully-support-screen-readers` pass on
`NSButton`'s inherited Space/Tab handling and the caller-supplied,
availability-aware `title` (see **Label** under Accessibility).
`should-make-operations-safe-to-repeat` passes because repeated `show(_:title:)` calls with
the same arguments always leave the button in the same observable state,
and repeated presses that re-run `openFontPanel(_:)` are likewise
idempotent: reassigning `NSFontManager.shared.target` and re-seeding
`setSelectedFont` to the same values are no-ops, and calling
`orderFrontFontPanel(_:)` again on an already-frontmost panel leaves it in
the same state. `should-separate-ui-logic-and-data` passes because the component
stores no font of its own beyond the in-memory `selectedFont` (see
#requirements/font-persistence). `should-store-in-platform-resource-files` fails because
the built-in `"System"` initial title is a hardcoded literal with no
localization key (see Localization).

`must-unit-test-business-logic` passes because `FontChooserButtonTests.swift` exercises the button directly: the chosen font drawn at the sample size, the chosen size surviving a small draw, the no-font case drawing the system font and recording nothing, the panel offering only font-picking parts, and the button handing back the font manager's target when its window is left.

