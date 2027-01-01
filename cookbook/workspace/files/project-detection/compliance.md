
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |

Notes: must-unit-test-business-logic is partial because `LanguageDetectionTests.swift`
covers `LanguageDetection.language(for:)`'s built-in and custom-override
paths (three tests) but not `lspLanguageId(for:)`, while `IDEDetector.swift`
— `IDEType`, `IDEProject`, and every function on `IDEDetector` — has no
test file anywhere in the repository (only compiled build artifacts were
found, no source test). should-separate-ui-logic-and-data passes because
`IDEDetector.swift` and `LanguageDetection.swift` are two independently
named files under `.../Model/Detection/`, each with one detection
responsibility, and `LanguageDetection` itself keeps "consult the user's
override" and "fall back to the built-in table" as two distinct steps
rather than one entangled one. must-make-user-facing-strings-localizable fails because
`IDEType.displayName`/`systemImageName` and the `"VS Code"` literal are
English-only literals with no localization mechanism (see Localization).
should-fail-gracefully-in-production-loudly-in-debug passes because every file-system read in `scan`,
`matchMarkers`, and `detectJetBrainsType` is wrapped in `try?`, so an
unreadable directory or unexpected entry degrades to an empty or partial
result rather than throwing or crashing (see Edge Cases).

