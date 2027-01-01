
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the type splits parsing
(`parse(_:)`, producing a private `Requirement`) from evaluation
(`accepts(_:)`), from floor reporting (`minimumVersion`), from the
no-claim predicate (`isUnconstrained`), each a single-purpose entry point
over one immutable `Requirement` value (`Overview`, `caret-operator`,
`minimum-version-floor`, `is-unconstrained-predicate`).
`should-validate-sanitize-escape-in-order` passes because every string handed to `init?(_:)` is
third-party, extension-author-supplied manifest text that is validated
against a fixed grammar rather than trusted: any shape outside it —
whitespace inside the range, an unsupported operator, a wrong component
count, a non-numeric or oversized component — is rejected via `nil`
(`unsupported-grammar-rejection`, `component-bound`, `vcer-011`,
`vcer-013`).
`should-return-typed-errors` passes because an unparseable string always
yields `nil` from `init?(_:)` — never a partial or best-guess
`Requirement`, never a thrown error a caller might fail to catch, and
never a crash, since `component-bound` guards the one arithmetic hazard
(`Int` overflow) through `SemanticVersion`'s own plausibility bound before
any comparison runs.
`must-unit-test-business-logic` passes: `VSCodeEngineRangeTests.swift` exercises every
operator (caret, minimum, exact, wildcard), the `x` wildcard component,
pre-release suffixes, the sub-1.0.0 compatibility rewrite and its
exact-match carve-out, every unsupported grammar shape, whitespace
handling, oversized components, `minimumVersion`, `isUnconstrained`, and a
registry-realism check (`declaredVersionAdmitsRealRanges`) against the
distinct `engines.vscode` ranges real Open VSX web extensions publish.

