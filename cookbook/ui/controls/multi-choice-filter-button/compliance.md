
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-search-sdk-before-custom-control and platform-design-languages pass because the
component is a stock pull-down/menu control with no custom drawing.
must-support-keyboard-and-switch-control passes on the platform's inherited keyboard support for
this control (Space/Return opens the menu; arrow keys and type-to-select
navigate it), unmodified by this component. must-fully-support-screen-readers passes
because the accessible name is the same title-based string always shown on
screen, and that string always states both the filtered axis and the
current selection (see **Label requirements** under Accessibility).
must-meet-wcag-aa-contrast is `partial` because the resolved theme colors are never
checked for contrast in source (see the open question on **contrast**).
should-store-in-platform-resource-files is failed because the "Any" and "{n} selected"
strings are hardcoded English literals with no localization key (see
Localization).

`should-separate-ui-logic-and-data` passes because the control owns only the menu, the title summary and the checkmarks, takes its choices as caller-supplied id/title/detail values and reports changes through `onChange`, leaving the meaning of an id to the caller. `must-unit-test-business-logic` is `partial`: `MultiChoiceFilterButtonConformanceTests.swift` (Tests/AgenticDeveloperHubSDKMacOSTests/UI/Controls) covers every vector except 016 (compile-time `private(set)`), 023 (a `fatalError` that cannot be caught) and 024 (main-actor isolation enforced at build time), which are skipped as unexercisable by a unit test.

