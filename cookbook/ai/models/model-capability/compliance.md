
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |

Notes: must-make-user-facing-strings-localizable fails because `title` and `detail` return
English-only literals with no localization mechanism (see Localization).
should-make-operations-safe-to-repeat passes because every function on `ModelCapability`
is a pure, stateless function of its arguments (see `pure-and-stateless`
and the Concurrent access edge case). should-separate-ui-logic-and-data passes
because the source's own doc comment draws an explicit boundary between
this type's "does it have this" axis and `ModelUseFacet`'s "what's it
good for" axis, and derives `.conversation` by calling into
`ModelUseFacet` rather than duplicating its heuristic.

`must-unit-test-business-logic` passes because `ModelCapabilityTests.swift` exercises the type directly: a reported capability being recognised, a curated tools flag counting, chat being read out of prose, and reasoning and vision never being inferred from prose, with `ProviderPickerTests.swift` covering its use in the picker.

