
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

Notes: `should-separate-ui-logic-and-data` passes because the JSONC preprocessor
addresses exactly one concern — turning JSONC bytes/text into strict JSON —
with no theme, snippet, extension-manifest, or presentation logic of its
own; it was extracted from a color-theme importer specifically to keep that
concern from being duplicated across readers. `must-unit-test-business-logic` is
partial: 21 of 23 vectors have a test, all in `JSONCPreprocessorTests.swift`. The strip, parse-to-object and normalize-to-strict-JSON operations are covered (comments, string-awareness, trailing commas, encodings, byte-order-mark handling, pass-through, re-encoding, both failure cases and concurrent calls). Skipped: foundation-json-022 (the absence of side effects cannot be observed from a unit test) and foundation-json-023 (a compile-time property: a call site passing an encoding list does not build). `should-return-typed-errors` passes because every failure path
rethrows the underlying JSON-parsing error unchanged, with no
swallow-and-continue anywhere the final result is concerned — internal
attempts exist only to test a candidate before committing to it, and each
is followed by a final attempt that lets any real error surface.
`should-fail-gracefully-in-production-loudly-in-debug` passes because the parse-to-object and
normalize-to-strict-JSON operations accept arbitrary caller-supplied
bytes — malformed JSON, a document that is only a comment, an unrecognized
encoding — and always resolve to either a valid result or a well-defined
thrown error, never a crash. `must-support-full-unicode` passes because the component
explicitly transcodes across six Unicode-capable encodings (UTF-8 and four
UTF-16/UTF-32 byte-order variants) before falling back to the caller's raw
bytes, and its character-level scanners operate on extended grapheme
cluster values, not raw code units, so multi-byte and combined Unicode
characters inside string literals are never misinterpreted as ASCII
punctuation.

