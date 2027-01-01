
| Check | Status | Category |
|-------|--------|----------|
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | partial | Privacy and Data |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-use-platform-secure-storage` passes: no plaintext secret is ever written to disk, `UserDefaults`, or the Keychain by
this component — `revealedSecrets` is transient, in-memory, and actively self-expiring
(`security-secret-not-persisted`). `should-validate-sanitize-escape-in-order` is `partial`: the fields whose shape actually
matters downstream are validated (`Slug.pattern` on storage-token names, the 36-character row-id bound,
the required-field checks on every create/add form), but free-text fields like a group's or token's
`description` and a member's `memberId` are only trimmed, not pattern- or length-checked, leaving that
enforcement to the server. `should-return-typed-errors` passes: every throwing path surfaces only
`HubError`, with the one intentional, documented divergence in `StorageTokensRail`'s create path
(covered above) rather than a silently swallowed exception. `must-make-user-facing-strings-localizable` fails outright — see
Localization; there is no localization mechanism anywhere in these five files. `should-collect-only-what-is-needed` is
`partial`: `revealedSecrets` can hold more than one plaintext secret at once (every token created in a
session without its detail ever being opened keeps accumulating), and neither `ApiTokenCreated` nor
`StorageTokenCreated` carries a redaction safeguard against being logged or printed whole (the
Disclosure safeguard under Privacy). `should-make-operations-safe-to-repeat` passes for the one operation named that way in the
source: `upsertGrant(groupID:_:)` — calling it twice with the same `target`/`crud` body produces the
same end state each time, by design (`AccessGrantUpsert` is explicitly an upsert, not an append).

`should-separate-ui-logic-and-data` passes: `ApiTokensRail`, `AccessListsTopic`, and `AuthenticationModule` build navigation levels and form specifications over injected data-source protocols and hold no networking or persistence of their own (`AuthenticationModels.swift` and the topic files import only `Foundation` and `AgenticDeveloperHubSDKHTDV`). `must-unit-test-business-logic` passes: `AuthenticationModuleTests.swift` covers the root level, the about notice, the API-tokens level, create-spec scope building and reveal, scope-helper legacy handling, catalogue-unavailable disabling of create, token detail and revoke, the shared storage section, and unknown paths; `AccessListsTopicTests.swift` covers listing, create validation and conflict, group, settings, members, and grants levels, the protected everyone group, and unknown paths.

