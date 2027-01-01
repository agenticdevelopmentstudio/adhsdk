
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on: the label's font tracking the theme's `.caption` role and
`sizeScale` (`should-use-dynamic-type-throughout`, per Appearance above); the enforced
3.0-minimum `.secondaryText` contrast that cannot be confirmed at 4.5:1 for
every theme (`must-meet-wcag-aa-contrast`, per the open question on
minimum-contrast-ratio in Accessibility above); the caption-prefixed visible
text versus the raw-`path`-only accessibility value, with no accessibility
label filling the gap (`must-fully-support-screen-readers`, per the Accessibility
section's Label requirements above); and the hardcoded `": "`
separator literal at `PathView.swift` (`must-make-user-facing-strings-localizable`, per
Localization above).

`should-separate-ui-logic-and-data` passes because `PathView` has one job, presenting a single already-known path string as one truncating line; it reads no filesystem, owns no setting and has no view model, and takes its label styling from the shared `makeValueLabel` factory. `must-unit-test-business-logic` passes because `PathViewTests.swift` exercises the view directly: the whole path survives truncation in the tooltip, accessibility value and selectable text, the label is one line truncated in the middle, the caption is drawn at the head, and a long path yields its width instead of widening the window.

