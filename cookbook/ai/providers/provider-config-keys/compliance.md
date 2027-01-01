
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | failed | Security |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | partial | Security |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because the file's only responsibility is formatting and naming storage keys; it performs no storage, no secret handling, and no business logic of its own. `should-make-operations-safe-to-repeat` passes because every function is a deterministic, side-effect-free computation of its arguments (see `pure-computation`). `should-collect-only-what-is-needed` passes because the file collects, stores, or transmits no data itself (see Privacy). `should-validate-sanitize-escape-in-order` fails because `field` — and the field names recorded in the newline-joined ledgers — are accepted with no character restriction, so a field key containing `\n` corrupts the ledger format the type itself documents (see `field-name-newline-safety`). `must-use-platform-secure-storage` is partial: the key format gives every field one address shared by the app and daemon, but nothing in this file enforces that a secret field is actually routed to a secure store — that enforcement lives entirely in each caller, so a future caller could store a secret field's value in a non-secure store under the exact same key with no safeguard from this type.

`must-unit-test-business-logic` is partial because `AIProviderConfigKeysTests.swift` (`testFieldKeyFormat`, `testModelAndLedgerKeys`, `testUniqueNameAppendsSuffix`) covers the key formats and ledger keys, but nothing exercises the newline-in-field-name behavior or the app/daemon uppercase-UUID parity beyond the format check.

