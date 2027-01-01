
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

`must-fully-support-screen-readers` is partial because the title label's text is present
and reads via the platform's default accessible-name behavior for this kind
of text field, but nothing in source marks it with an accessibility heading
role, so screen-reader users cannot navigate panel headings the way heading
navigation would let them (see Accessibility above).
`must-make-user-facing-strings-localizable` passes because `title` and `caption` are entirely
caller-supplied strings, with no user-visible string literal owned by this
component itself.

should-separate-ui-logic-and-data is passed: `PanelHeadingView` only shows a title and an optional caption, delegating caption wrapping to `ExplanationView` rather than duplicating the wrap policy. must-unit-test-business-logic is partial: no dedicated `PanelHeadingViewTests.swift` exists, but `KeyCommandsPanelHierarchyTests.swift` (`testTheScopeHeadingCarriesTheExplanation`, `testThePanelHeadsEachScopeOnceAndOnlyWhenItHasSections`) builds real panels and asserts a heading's `titleLabel` and `captionLabel` text; the no-caption path and layout are untested.

