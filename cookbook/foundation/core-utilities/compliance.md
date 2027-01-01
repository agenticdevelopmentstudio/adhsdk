
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |

`should-separate-ui-logic-and-data` passes because each of the six files owns exactly
one concern (Codable-field exclusion, Keychain access, logger
construction, a math clamp, version parsing, text folding) with one
coupling: the secret store conforms to the logger factory contract, and no other file in this ingredient imports another.

`must-unit-test-business-logic` is `partial`: 31 of 39 vectors have a test. `KeychainHelperTests.swift` and `LoggableConformanceTests.swift` (SDK tests), `SemanticVersionTests.swift`, `TextFoldingTests.swift`, `CGFloatClampedTests.swift` and `CodableIgnoredConformanceTests.swift` (Core tests) cover them. Skipped with a reason: fc-004 (the test host always has a bundle identifier), fc-014 (needs the keychain-access-groups entitlement), fc-017 (the unified log is not observable), fc-018 and fc-021 (source-review vectors), fc-031 (the process locale cannot be switched), fc-036 (`Logger` has no equality) and fc-042 (the off-macOS half cannot run on macOS).

`should-return-typed-errors` passes because every fallible operation reports
its outcome through its return value — `KeychainHelper.set`/`.delete`
return `Bool`, `.get` returns `String?`, `SemanticVersion.init?` returns an
optional, and `.read` throws a `KeychainReadError` for any failure other
than not-found, so a caller that needs to tell a failed lookup from a
missing key has a way to (see `keychain-get-error-ambiguity` above for the
one place `get` stays coarse).

`must-use-platform-secure-storage` passes because `KeychainHelper` is the only file in this
ingredient that stores sensitive material, and it stores it exclusively as
macOS Keychain generic-password items via `SecItemAdd` —
never in `UserDefaults`, a file, or any other unencrypted location.

`must-not-log-pii` passes because every log call site in
`KeychainHelper.swift` interpolates only the account key and a status or
scope, never the secret string itself.

