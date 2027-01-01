
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

Notes: must-degrade-gracefully passes because every malformed or unexpected
input — an unparseable `baseURL`, a `baseURL` that trims to empty, garbage
JSON, or a JSON entry with wrong-typed fields — resolves to `false`, `nil`,
or `[:]` rather than a thrown error or a crash. should-return-typed-errors is
partial because both the whole-document and per-entry decode failures in
`parseSizes(_:)` are discarded via `try?` with zero diagnostic signal, so a
caller cannot distinguish "server returned no models" from "server returned
garbage" (see Logging). must-detect-corrupt-data is partial because
`parse-sizes-array-order-last-write-wins` lets two distinct `models`
entries silently overwrite each other's size under a colliding `name`/`model`
key, with no validation or reported conflict. must-make-user-facing-strings-localizable passes
because the source contains no user-facing string literal at all to
hardcode — its only string literals are the fixed `loopbackHosts` set, the
`"/v1"` and `"/api/tags"` path fragments, and JSON key names, none of which
is displayed to a user (see Localization).

`should-separate-ui-logic-and-data` passes because `LocalModelServer` holds only pure helpers (loopback detection, tags URL derivation, size parsing and lookup) with no I/O or cache of its own; fetching and caching live in `LocalModelCatalog` and `LocalProviderModelStore`. `must-unit-test-business-logic` passes because `LocalModelServerTests.swift` covers loopback versus remote hosts, stripping the `/v1` suffix from the tags URL, indexing both name and model keys with `:latest` tolerance, garbage input, and a malformed entry not discarding the rest of the listing.

