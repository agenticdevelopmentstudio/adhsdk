
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | platform-compliance |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

should-separate-ui-logic-and-data passes because the control holds only a `Spacing`
value and an `onChange` closure, with all settings/persistence concerns
pushed to `SpacingSettingsBinding`, a separate type (per the type's own doc
comment). must-support-platform-theming passes because every color this file paints
comes from `SemanticPalette` tokens, never a raw literal.
should-search-sdk-before-custom-control and platform-design-languages pass because number
entry uses stock `NSTextField`/`NSStepper`, and Reset uses a stock
`NSButton` with the standard rounded/small bezel. must-support-keyboard-and-switch-control passes
because every number is reachable and editable by Tab plus the arrow keys
(tab-order-is-picture-order, arrow-keys-adjust-focused-field).
must-fully-support-screen-readers is partial because the arrow buttons carry an
accessible description but the number fields and steppers do not (see
Accessibility: Label requirements). must-meet-wcag-aa-contrast is partial because the
diagram's borders and fills are theme-token-driven but have no verified or
Increase-Contrast-aware path (see the open question on
minimum-contrast-ratio). should-store-in-platform-resource-files fails because every
user-facing string in this file is a hardcoded literal with no
localization mechanism (see Localization).

`must-unit-test-business-logic` is `partial`: `UI/SpacingTests.swift` (`SpacingControlConformanceTests`, plus the existing edit-rule, layout, accessibility and reset classes) covers 22 of 28 vectors through the control's own arrows, fields, Reset button and field delegate. Skipped: 012 (a pressed arrow exists only inside AppKit's mouse-tracking loop), 013, 014 and 026 (the drag handle is file-private and runs a live mouse event loop, so no drag can be injected) and 028 (main-actor isolation, enforced at build time). Vectors 024 and 027 are asserted for the field and Reset fonts and the field text colour only; the frame and pane colours are painted in `draw` and are not asserted.

