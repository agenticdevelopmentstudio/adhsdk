
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy & Data |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`must-fully-support-screen-readers` is partial because the refresh button has no explicit
`.accessibilityLabel` (see **refresh-button-label**);
`must-support-keyboard-and-switch-control` passes because every interactive element is a standard,
keyboard-focusable `Toggle`/`Button`. `must-meet-wcag-aa-contrast` and
`must-make-user-facing-strings-localizable`/`should-store-in-platform-resource-files` are partial for the same two
source-documented exceptions: the context badge's `Color(hex: ctx.color) ??
.blue` fallback sits outside the theme palette, and the `(untitled)` fallback
is routed through `Text`'s verbatim `String` initializer instead of a
localization key. `should-use-dynamic-type-throughout` is partial because the source
resolves every font through `theme.font(_:)` and this file cannot tell
whether that palette scales with the system text-size setting.
`should-collect-only-what-is-needed` passes because the Privacy section shows the view reads
only currently-running window data needed for display, filtered by
`appState.settings.hiddenApps`, and persists nothing.

`should-separate-ui-logic-and-data` is `partial` because `WindowExplorerView` renders the grouped list but its `refreshAsync` also enumerates windows, filters them by size, visibility and hidden apps, and enriches titles through the accessibility API inside the view, work that belongs in a model or service the view reads from. `must-unit-test-business-logic` is `failed`: `WindowExplorerViewConformanceTests.swift` (under `Tests/AgenticDeveloperHubSDKMacOSTests/SystemWindows/`) names all 34 vectors, but every one is skipped because the behavior sits in the view's private body and its private `refreshAsync` scan, which reads the live window server, `NSWorkspace` and the Accessibility API directly, with no seam a unit test can drive. Moving the scan into a model, as the should-separate-ui-logic-and-data note asks, would make the filter, enrichment, sorting, selection and select-all vectors testable.

