
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the source's own doc comment states
the reason for the type's existence: the same denylist check was needed by
both `VSIXInstaller` and `OpenVSXClient.detail` against the same kind of
manifest field, and only one of the two callers had it, so the rule was
pulled into this one predicate rather than left duplicated (`pure-function`,
Overview). `should-validate-sanitize-escape-in-order` passes with a documented nuance: the
predicate refuses a value containing `/`, `\`, `:`, a leading `.`, or a
control character rather than escaping or stripping it — see the "refused,
not escaped" Design Decision above — so it satisfies the check by rejection
rather than by cleansing (`forward-slash-refused`, `backslash-refused`,
`colon-refused`, `leading-dot-refused`, `control-character-refused`).
`must-support-full-unicode` passes because the check is deliberately scalar-level and
a denylist of shapes rather than an allowlist of characters, so it accepts
internationalized publisher and extension names by design
(`non-ascii-accepted`, test `internationalisedNamesAreAccepted`).
`must-unit-test-business-logic` passes: nine test functions in
`ExtensionIdentityComponentTests.swift` exercise every refusal branch, the
ordinary and internationalized acceptance paths, the interior-dot exception,
the encoded-separator exception, and the exact numeric edges of the
control-character range.

