
| Check | Status | Category |
|-------|--------|----------|
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | internationalization |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | platform-compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

Statuses rest on: every color resolved from the active `SemanticPalette`
and re-applied on every theme change via `ThemePaletteObserver`, matching
the window's own ground rather than a fixed value (must-support-platform-theming);
`primaryTextColor` carrying no enforced minimum-contrast floor the way
`secondaryText` does, so its contrast against `windowBackgroundColor` is
unverified per-theme (must-meet-wcag-aa-contrast — see Accessibility); `setHelp(_:)`
rebuilding the panel with no accessibility notification or focus move to
announce the change (must-fully-support-screen-readers — see Accessibility); the three
literal English strings ("Help", "No Help Yet", the empty-state sentence)
being set as AppKit `stringValue`s with no localization lookup anywhere in
source (must-make-user-facing-strings-localizable, should-store-in-platform-resource-files — see Localization);
and every topic string being rendered as caller-supplied `NSTextField`/
`ExplanationView` text with no special-casing of its contents
(must-support-full-unicode).

`should-separate-ui-logic-and-data` passes because the view only renders a `HelpContent` value it is handed through `setHelp(_:)` and re-themes from the palette; it does no lookup, navigation or persistence, and the drawer controller owns when help changes. `must-unit-test-business-logic` is `partial`: `Help/HelpContentTests.swift` covers help-content-view-001 through -009 and -011; -010 (the archived-construction refusal calls `fatalError` and cannot be caught) and -012 (`@MainActor` isolation is enforced at build time, so no test can express it) are skipped.

