
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

`should-return-typed-errors` is **partial**: a malformed required field sinks
the whole entry (and, for a page, the whole page) with a visible thrown
error, but a malformed optional or URL-shaped field resolves silently to
`nil` with no diagnostic recorded anywhere in this file — unlike the
sibling `ExtensionManifest.DecodingFailure` mechanism, there is no record a
caller can inspect to learn that a specific field failed to parse.
`should-fail-gracefully-in-production-loudly-in-debug` is **partial** for the same reason from the other
direction: per-field URL isolation exists, but no per-array-element
isolation exists for `OpenVSXSearchPage.extensions` (see Design Decisions).
`must-detect-corrupt-data` **passed**: every field this file decodes is carried
through unmodified (the URL-as-`String` choice is a type projection a
computed accessor reverses on demand, not a data loss), and none of these
types declares `Encodable`, so there is no lossy round-trip to assess.
`should-make-operations-safe-to-repeat` **passed**: decoding and `installability(forHostVersion:)`
are both pure functions of their inputs; two decodes of byte-identical JSON
produce `Equatable`-equal values (open-vsx-catalog-017).
`should-separate-ui-logic-and-data` **passed**: this file only models and evaluates
registry metadata — it performs no network request, no file I/O, and no
installation step, all of which live in `OpenVSXClient.swift` and
`VSIXInstaller.swift` outside this recipe's scope. `must-unit-test-business-logic`
**passed**: `OpenVSXCatalogTests.swift` exercises decode robustness for
every URL-shaped field, absent-vs-empty `files`, case-folded identifiers,
and every branch of `installability(forHostVersion:)`, including its
check ordering. `should-validate-sanitize-escape-in-order` **passed**: every value parsed from
untrusted registry text (`URL.init(string:)`, `SemanticVersion.init?`,
`VSCodeEngineRange.init?`) is parsed defensively and yields `nil` on
failure rather than crashing or trusting the input. `must-make-user-facing-strings-localizable`
**passed**: this file defines no user-facing display string to flag (see
Localization) — every string literal in it is a JSON protocol key or a
programmatic case name.

