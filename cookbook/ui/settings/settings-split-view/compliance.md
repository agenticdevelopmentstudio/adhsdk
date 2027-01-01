
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

Statuses rest on: this file delegating row
rendering to `PanelListViewController`, help chrome to `PanelHostView`, and
scroll wrapping to `PanelScrollView` rather than reimplementing any of them
(should-separate-ui-logic-and-data); the search field's arrow-key redirect and the
unmodified standard `NSSplitViewController` tab order (must-support-keyboard-and-switch-control);
`should-search-sdk-before-custom-control` resting on this file composing only stock
`NSSplitViewController`/`NSSplitViewItem`/`NSSearchField` behavior with no
custom-drawn chrome. `must-fully-support-screen-readers` is `partial`: the search
field's accessible description is the AppKit-default `placeholderString`,
but that placeholder is the unlocalized `"Search"` literal documented under
Localization, so a non-English VoiceOver user would hear an English word
regardless of the app's language.

`must-unit-test-business-logic` is partial: `ThemedSplitViewOrientationTests.swift` builds `SplitViewController` and asserts its split view is side by side, and the collaborators it delegates to are tested separately (`SettingsSearchIndexTests.swift`, `SettingsNavigationHistoryTests.swift`), but panel add/remove, selection, the search redirect, help routing and sidebar autosave have no test of their own.

