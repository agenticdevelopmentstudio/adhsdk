
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because naming a URL (`hostDocumentURL`,
`url(forFile:)`), deciding what a URL names (`target(of:)`), and deciding
whether a path is contained (delegated entirely to `ExtensionResourcePath`)
are three distinct responsibilities that this file keeps apart rather than
folding into one function (`resource-url-naming-only`, `containment-
delegation`). `should-validate-sanitize-escape-in-order` passes because every URL this file
decides on is, per its own header comment, from a hostile webview page, and
`target(of:)` never trusts it: scheme, panel identity, and file containment
are each checked in order before a `.file` result is ever returned
(`scheme-validation-first`, `panel-validation-second`, `candidate-
canonicalization`). `should-return-typed-errors` passes because the three
failures this file defines are never swallowed — they are typed, `Equatable`,
`LocalizedError`-conforming cases a caller must catch, and the one production
caller this recipe traced (`WebviewSchemeHandler`) does catch and act on
every one of them (`error-case`, `error-message`). `must-unit-test-business-logic`
passes: `WebviewResourceURLTests.swift` exercises the naming round trip
(including percent-encoding), the host document, every refusal path
(no roots, outside every root, a name-prefix sibling, the root itself, a
traversal, a wrong panel, a wrong scheme), and the scheme constant's shape
directly. `must-make-user-facing-strings-localizable` fails: `errorDescription` returns one of
three fixed English sentences with no localization lookup of any kind, so
the message an extension author or developer sees when a resource is
refused is English regardless of the host's locale (`error-message`,
Localization).

