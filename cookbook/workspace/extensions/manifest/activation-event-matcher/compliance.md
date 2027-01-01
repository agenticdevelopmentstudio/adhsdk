
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the source splits the contract
across five single-purpose types rather than one monolith: `ActivationEvent`
only parses one manifest string, `WorkspaceScan` only prepares one scan's
paths for reuse, the file-local `GlobPattern` only matches a glob against a
decomposed path, and `ActivationEventMatcher` only orchestrates those three
plus the `contributes.commands` implicit-activation rule
(`parse-triage`, `glob-triage`, `implicit-activation-floor`, Overview).
`should-validate-sanitize-escape-in-order` passes because every `activationEvents` entry and
every `workspaceContains:` glob is third-party, extension-author-supplied
text that the parser validates against a fixed grammar rather than trusting:
an entry outside the seven recognized shapes is rejected
(`unrecognized-entry-rejection`), and a glob using an unsupported construct —
a `[...]` character class, a leading `!`, or a nested brace group — is
rejected rather than approximated as a literal, which the source's own doc
comment states is deliberate so an unsupported construct can never "match
paths its author never intended" (`glob-syntax-unsupported`).
`should-return-typed-errors` passes because a failure to recognize or parse an
entry is never swallowed: it is always captured in a typed result the
caller can inspect — `unrecognizedEvents` for an entry `ActivationEvent`
could not parse, and `unsupportedPatterns` for a `workspaceContains:` glob
`GlobPattern` could not parse — rather than being silently dropped
(`parse-triage`, `glob-triage`).
`must-unit-test-business-logic` passes: `ActivationEventMatcherTests.swift` exercises
parsing (every recognized shape, empty and empty-payload rejection,
whitespace trimming), matching (every `ActivationTrigger` case), implicit
activation (at, above and below the 1.74.0 floor, the unconstrained-`*`
case, and an unparseable engine), and the glob matcher (literal, `?`, `*`,
whole-segment `**`, brace alternation, and the rejected `[...]`/`!` shapes).

