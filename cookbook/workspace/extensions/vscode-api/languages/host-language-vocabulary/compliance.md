
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| [adc.guideline.testing.properties-of-good-tests](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e5af9ba5-f484-40c3-9738-470090f5241c) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because `HostLanguageVocabulary` does
exactly one thing — compose two already-deterministic identifier sources
into one deduplicated, ordered array behind a single computed property —
and delegates all decoding, manifest parsing, and JS/Swift bridging to
`LanguageContributionPoint` and `MainThreadLanguages` respectively
(`Overview`, `protocol-conformance`, `computed-not-cached`).
`must-unit-test-business-logic` passes because `MainThreadLanguagesVocabularyTests.swift`'s
`HostLanguageVocabularyTests` suite exercises the production conformer
directly — never a double for either side — asserting the built-in/contributed
dedup, the presence of `CodeLanguage.default`'s identifier, and the
built-ins-first ordering (`hlv-001` through `hlv-003`).
`properties-of-good-tests` passes because each test in that suite constructs
its own `LanguageContributionPoint` and `HostLanguageVocabulary`, asserts a
single concrete outcome with `#expect`/`#require`, and shares no mutable
fixture state across tests, so every test is fast, isolated, repeatable,
and self-validating.
`should-fail-gracefully-in-production-loudly-in-debug` passes because the built-in loop's `seen.insert` guard
and the contributed loop's `where seen.insert(id).inserted` clause together
ensure that any number of duplicate or unexpected identifiers from either
source — including a contribution that names an existing built-in exactly —
are absorbed by deduplication rather than causing a crash or a corrupted
result (`built-in-deduplication`, `contributed-deduplication`, Edge Cases
— Boundary values).

