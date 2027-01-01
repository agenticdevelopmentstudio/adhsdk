
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

Separation of concerns passes because the file holds only override values, the caret-shape enum and `isEmpty`; resolution against settings, tone derivation and the SwiftTerm mapping live in other files. Unit-test coverage fails because the only test that names these types (`BubbleTruncationTests`) uses `ThemeTerminalOptions` as a fixture, so the `isEmpty` logic, the synthesized coding and the shape raw values have no direct assertions. must-make-user-facing-strings-localizable fails because `TerminalCursorShape.label` returns English literals with glyphs, not table lookups. Data integrity is partial: the structs store padding, font size and font name without any range or existence check, and an unknown cursor-shape string fails the whole theme decode.

