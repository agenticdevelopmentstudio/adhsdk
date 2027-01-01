
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |

should-search-sdk-before-custom-control and platform-design-languages pass because the bar
composes standard SwiftUI controls (`Button`, `Toggle`, `Text`, `Image`) with
system styles (`.borderless`, `.checkbox`) and a system `.popover`, rather
than custom-drawn chrome. must-support-keyboard-and-switch-control is partial: these are standard,
framework-provided controls, but the toggle button uses `.buttonStyle(.borderless)`,
and a borderless SwiftUI button on macOS is only Tab-reachable when Full
Keyboard Access is enabled; no keyboard-navigation test of this bar exists in
source. must-fully-support-screen-readers is partial: button and row labels come from visible
`Text` content with no explicit override, but the "server.rack" icon is a
separate, ungrouped accessibility element next to the button (see **Label
requirements** under Accessibility, and **icon-grouping**)
and no explicit announcement accompanies a label or toggle-state change.
should-store-in-platform-resource-files is failed because the button's three label strings
and the "Unknown" row fallback are unlocalized `String` values with no
string-table lookup (see Localization). should-separate-ui-logic-and-data passes because
`MCPChipsBarViewModel` owns all registry/binding logic, leaving
`MCPChipsBar` and `MCPServerPicker` as plain rendering of that model's
published state.

`must-unit-test-business-logic` is partial: `packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKMacOSTests/Chat/MCPChipsBarViewConformanceTests.swift` runs 3 of the 26 conformance vectors (V3 hosted content fills the bar, V6 active ids snapshotted at init, V7 sorted names) plus a check that later registry updates are followed, reading the private view model by reflection. The other 23 are skipped because the SwiftUI views and the model's `isActive` and `toggle` methods are private and cannot be inspected or driven from a unit test, or because the vector is a compile-time isolation guarantee.
