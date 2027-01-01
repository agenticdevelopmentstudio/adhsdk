
| Check | Status | Category |
|-------|--------|----------|
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-validate-sanitize-escape-in-order` **passed**: `escapedForScriptElement(_:)` escapes every
character an extension-authored `initialState` could use to break out of
the `<script>` element it is embedded in, and both break-out families —
closing the script tag early, opening an HTML comment — are covered by a
named test each (webview-host-document-009, webview-host-document-010).
`should-separate-ui-logic-and-data` **passed**: this file only assembles the document
and generates the bootstrap script; decoding the messages that bootstrap
sends back is a separate component's job (`WebviewMessageRelay` in
`WebviewPanelViewController.swift`), not this one's.
`must-unit-test-business-logic` **passed**: `WebviewHostDocumentTests.swift` exercises
head insertion, the no-head fallback across three markup shapes, case
insensitivity, markup passthrough, both state-embedding paths, both
break-out families, and the two shared bridge names. `should-return-typed-errors`
is **partial**: `html(wrapping:initialState:)` has no error path of its own
to swallow, but the one place an error can occur — a non-nil `initialState`
that is not valid JSON — throws inside a JavaScript IIFE with no signal
reaching this file's caller (**initial-state-json-validity**).
`should-make-operations-safe-to-repeat` **passed**: `html(wrapping:initialState:)` is a
pure function of its two arguments; repeated calls with identical arguments
return identical strings. `must-make-user-facing-strings-localizable` **failed**: the
acquire-once error message is hardcoded English with no lookup table or
locale parameter anywhere in this file (see Localization) — a plain,
honestly-reported gap in the source, not a hidden one.

