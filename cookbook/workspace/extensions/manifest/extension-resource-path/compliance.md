
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because the file cleanly splits three
responsibilities across three types: `ExtensionResourcePathError` only names
and describes one failure, `ExtensionResourcePath` only resolves and checks
containment, and `InstalledContentLocation` only composes locations — none of
the three reads a manifest, parses JSON, or performs a file read
(`error-case`, `single-base-resolve`, `application-support-composition`).
`should-validate-sanitize-escape-in-order` passes because every `declared` string is
extension-author-supplied, untrusted text, and `resolve` never trusts it: it
is resolved, symlink-canonicalized, and checked against a component-wise
containment rule before any caller is handed a `URL` to read
(`candidate-construction`, `escape-refusal`, `symmetric-canonicalization`);
the source's own header comment names the exact vulnerability class this
closes. `should-return-typed-errors` passes because the one failure this file
defines is never swallowed — it is a typed, `Equatable`,
`LocalizedError`-conforming case a caller must handle, and every production
caller (`ThemeContributionPoint`, `SnippetStore`, `ExtensionHost`) does
handle it, either recording it for display or re-throwing it as its own
richer error (`escape-refusal`, `error-message`). `must-unit-test-business-logic`
passes: `ExtensionResourcePathTests.swift` exercises both `resolve`
overloads, the flagless-base case, the escape refusal and its message, and
the containment primitive directly (a prefix-sharing sibling, self-
containment, a deep descendant, a symlinked base, and a symlink-planted
escape), and its `InstalledContentLocationTests` suite exercises both
`InstalledContentLocation` factories and the injected-home override.
`must-make-user-facing-strings-localizable` fails: `errorDescription` returns a fixed English
sentence with no localization lookup of any kind, so the message an
extension author sees when a path escapes is English regardless of the
host's locale (`error-message`, Localization).

