
| Check | Status | Category |
|-------|--------|----------|
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

This status rests on `Badge.swift`: `contrastingTextColor(on:)` uses an
unverified perceptual-luminance heuristic rather than a WCAG contrast-ratio
computation, so a specific minimum ratio cannot be confirmed from the source
alone (`must-meet-wcag-aa-contrast`).

`should-separate-ui-logic-and-data` passes because `Badge.swift` owns only the pill shape, padding and text styling and takes its text, color and style from the caller rather than deriving them from a status vocabulary of its own. `must-unit-test-business-logic` is `partial`: `UI/BadgeConformanceTests.swift` covers badge-001 through badge-013 and badge-016; badge-014 (`@MainActor` isolation is enforced at build time) and badge-015 (the archived-construction refusal calls `fatalError` and cannot be caught) are skipped.

