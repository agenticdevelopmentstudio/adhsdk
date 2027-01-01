
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-return-typed-errors` is **partial**: every `contributes.*` array/dictionary
entry failure is recorded as a typed `DecodingFailure` the caller can act on,
but `Command.icon`'s object-form fallback and every `ConfigurationProperty`
field drop a wrong-typed value with no `DecodingFailure` recorded anywhere
— a real, documented gap between `DecodingFailure`'s own doc comment claim
and its leaf-type behavior (see Design Decisions). `should-fail-gracefully-in-production-loudly-in-debug`
**passed**: `LenientDecoding.array`/`.dictionary`/`.value` isolate failures
at array-element, keyed-location, and single-field granularity throughout,
so one malformed entry never sinks a sibling. `must-detect-corrupt-data` is
**partial**: `Contributions.encode(to:)` is deliberately lossy — it omits
`decodingFailures` and every entry that failed to decode — so a round-trip
through this type is not a faithful copy of the manifest that was decoded
(**contributions-encode-lossy**). `should-make-operations-safe-to-repeat` **passed**:
decoding is a pure function of its input `Data`; two decodes of
byte-identical JSON produce `Equatable`-equal values.
`should-separate-ui-logic-and-data` **passed**: the element/location-isolation logic
lives once in `LenientDecoding`, shared by both `ExtensionManifest.init(from:)`
and `Contributions.init(from:)`, rather than duplicated per contribution
type. `must-unit-test-business-logic` **passed**: `ExtensionManifestTests.swift`
exercises identity strictness, every lenient top-level field, single-object
tolerance, per-element and per-location isolation, the tri-state capability
decode, case-folded identifiers, and the `unreadableKeys` encode exclusion.
`must-make-user-facing-strings-localizable` **failed**: every `describe(_:)`/`jsonName(of:)`
string is hardcoded English with no lookup table or locale parameter
anywhere in this file (see Localization) — a plain, honestly-reported gap in
the source, not a hidden one.

