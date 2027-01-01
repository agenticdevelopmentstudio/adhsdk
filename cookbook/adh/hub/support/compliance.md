
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Notes: must-unit-test-business-logic passes because `SupportTests.swift` carries
meaningful, behavior-specific assertions for every public operation
across all seven files — every requirement above traces to a named test
method, with only the two boundary cases noted in Conformance Test
Vectors 022 and 023 derived from source inspection rather than an
existing test. should-separate-ui-logic-and-data passes because each of the seven
files is a single, independent concern (dates, error normalization,
blank-string handling, JSON values, rail-path lookups, slug rules, or the
form/notice factory), none imports another, and none holds an AppKit/
UIKit dependency beyond `FormDetails`'s single `FormViewController` call.
should-return-typed-errors passes because every failure path in these seven
sources — `HubError.wrap`'s two forms and `JSONValue.parse`'s decoding
catch — converts its input into a named `HubError` case rather than
dropping it or letting a foreign error type escape, per Edge Cases' Error
states. must-detect-corrupt-data passes because `JSONValue`'s hand-written equality
and hashing keep an integral `.number` and the `.int` it decodes back as
provably indistinguishable, closing the exact `isDirty`-baseline
corruption the source's own comment describes, and because `Slug.make`'s
hyphen-flushing order provably keeps its non-empty output within
`Slug.pattern`. must-make-user-facing-strings-localizable fails because every user-facing
string these sources produce — `FormDetails.unavailableMessage`,
`Slug.patternMessage`, `JSONValue.parse`'s `"Invalid JSON: "` prefix, and
`HubDates.display`'s default `"—"` fallback — is a hardcoded English
literal with no localization key, per Localization above.

