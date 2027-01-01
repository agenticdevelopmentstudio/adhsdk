
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because the registry owns storage, resolution
and the change signal only, while secret custody sits behind `ModelSecretStore`,
plugin discovery and request execution behind `DaemonAIChat.PluginRuntime`, and
the mapping from a stored configuration to a request bag in
`AIPluginDescriptor+Request.swift`. `must-unit-test-business-logic` is partial:
`ModelRegistryTests.swift` covers ordering, secret handling, timestamps, removal,
validation, role and selector resolution, request values, plugin listing, `test`,
the change signal and the wire forms, a failing secret write and its rollback, a corrupt row,
and `create` (including concurrent creates), but no test covers `listModels`,
the change coalescing, the keychain choice, or a selector with an unknown type. `must-use-platform-secure-storage` passes because secret values go
only to the Keychain and never into the SQLite file or the entry JSON.
`should-return-typed-errors` is partial: a failed secret delete throws
`removeFailed` (`secret-removal-failure`), but a failed live model list
silently falls back to the static list. `must-detect-corrupt-data` is partial because
the row's read-modify-write is one transaction (`concurrent-upsert`) and a
failed call rolls its Keychain writes back (`secret-write-rollback`), but that
rollback is best effort, not part of the transaction. `must-make-user-facing-strings-localizable` fails because every error
description and the empty-reply message are English literals with no
localization mechanism.

