
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-return-typed-errors` is **failed**: every failure this file can
encounter — an unreadable directory, an unreadable table file, malformed
JSON/JSONC, an unserializable rewritten tree — is caught with `try?` and
discarded with no signal of any kind, not a thrown error, not a return
value, and not a `DecodingFailure`-style record the way `ExtensionManifest`
produces for its own decode failures (see Logging and Design Decisions).
`should-fail-gracefully-in-production-loudly-in-debug` **passed**: `localize` never throws and every one of its
internal helpers has a defined, total fallback for every failure mode.
`must-detect-corrupt-data` is **partial**: when a table is present, the manifest is
rewritten by parsing and re-serializing through `JSONSerialization`, which
is not a byte-identical round trip — key order and number formatting can
change — though this is only exercised when at least one placeholder needs
resolving (**unchanged-when-no-table** avoids it entirely otherwise).
`should-make-operations-safe-to-repeat` **passed**: `localize` is a pure function of its
three arguments and the current contents of `directory`; two calls with
unchanged inputs produce identical output. `should-separate-ui-logic-and-data`
**passed**: this file's sole responsibility is placeholder resolution,
sitting beside the manifest it serves and shared by both of its readers
rather than duplicated in each. `must-unit-test-business-logic`
**passed**: `ExtensionManifestLocalizationTests.swift` exercises the default
table, language and region preference, gap fill-in from the default table,
fallback to the default for an untranslated locale, both table-entry
shapes, the byte-identical no-op path, an unresolved key staying visible, a
non-placeholder string containing `%` being left alone, an unreadable table
not sinking the manifest, and non-string values surviving the rewrite.

