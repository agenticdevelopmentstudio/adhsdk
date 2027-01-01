
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | passed | Internationalization |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`must-fully-support-screen-readers` is partial because both footer buttons have an empty
title and an image built with `accessibilityDescription: nil`, with no
explicit accessibility label set in source (see Accessibility);
`must-support-keyboard-and-switch-control` passes because both are stock `NSButton`s with no
override disabling AppKit's default keyboard focus/activation.
`should-store-in-platform-resource-files` and `must-make-user-facing-strings-localizable` fail because all five
user-facing strings are literal `String`s assigned to `toolTip`/`prompt`/
`message` (see Localization); `must-support-rtl-languages` passes because the layout
uses only `leadingAnchor`/`trailingAnchor` constraints, which AppKit mirrors
automatically for right-to-left locales. `should-collect-only-what-is-needed` passes because
`directories`/`selection` change only in response to an explicit user action
(the open panel, or a click in the tree), never automatically (see Privacy).

`should-separate-ui-logic-and-data` passes because `FileBrowserViewController` composes the browser from separate parts, with per-root tree state in `FileTreeManager`, the outline in `FileTreeOutlineViewController`, the roots list in the `FileBrowserRootsModel` observable object, and pane teardown and selection description in the `PaneContentTeardown` and `PaneSelectionDescribing` extensions. `must-unit-test-business-logic` is partial: `FileTreeManagerInjectedProviderTests.swift` constructs the real controller to check provider injection and per-root scoping, and `FileBrowserRestorationStateTests.swift` and `SelectionSyncTests.swift` cover the restoration state and selection sync it relies on, but no test drives its layout, multi-root header, or teardown.

