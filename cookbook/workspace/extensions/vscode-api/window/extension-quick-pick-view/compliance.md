
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` pass because
every control (`NSSearchField`, `NSTableView`, the checkbox `NSButton`) is
a stock AppKit control themed via `ThemeRole`, not a custom-drawn
substitute; `must-support-keyboard-and-switch-control` passes because arrow keys, Return, and
Escape all reach the model through `PickerKeyboardController`;
`must-fully-support-screen-readers` is partial because the multi-select checkbox
carries no accessibility label linking it to its row's title (see
Accessibility above); `should-separate-ui-logic-and-data` passes because all
filtering, selection, and checked-set state lives in the AppKit-free
`ExtensionQuickPickModel`, not in this view controller.

`must-unit-test-business-logic` passes: the filtering, selection and checked-set logic is covered by `ExtensionQuickPickModelTests.swift`, the controller's row-click behavior (a separator click never accepts or checks, a real row accepts or toggles, a negative row is a no-op) by `ExtensionQuickPickViewControllerTests.swift`, and the `vscode.window` bridge by `MainThreadWindowQuickPickTests.swift`.

