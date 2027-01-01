
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes because `OpenVSXClient` delegates the two
concerns it does not own: identity safety to
`ExtensionIdentityComponent.isSafe` and bounded body reading to
`BoundedBodyLoader`, keeping its own code to URL composition, status
checking, and decoding (`stateless-value-type`, Overview). `must-unit-test-business-logic`
passes: 27 test functions across `OpenVSXClientTests.swift` and
`OpenVSXClientLimitsTests.swift` exercise every public method's happy path,
every `OpenVSXError` case, both ceilings at their exact boundaries, every
refused URL scheme, and case-insensitive scheme matching.
`should-return-typed-errors` passes: every failure mode this type detects
raises a specific, `Equatable` `OpenVSXError` case rather than returning
`nil` or logging and continuing — with the documented exception that a
session-level failure below this type (network unreachable, cancelled)
propagates as its own error type rather than being wrapped, which is stated
plainly as the `network-failure-propagates-untyped` requirement rather than
hidden. `should-validate-sanitize-escape-in-order` passes: `requireSafeComponent` refuses a
path-traversing `namespace`/`name`/`version` before any request is composed,
and `requireFetchable` refuses a non-`https` or hostless artifact URL before
any request is made (`detail-identity-validated`,
`artifact-scheme-and-host-required`). `must-detect-corrupt-data` passes: the response
byte count is bounded before any JSON decode is attempted, the HTTP status
is checked before both the ceiling-refusal report and the decode, and a
non-UTF8 artifact is refused by `text(at:)` rather than mangled
(`status-checked-before-decode`, `text-requires-utf8`). `should-fail-gracefully-in-production-loudly-in-debug` is
partial: a single failed request — whether a bad status, an oversized body,
or a session-level network error — is reported immediately with no retry or
backoff of any kind; the source's own framing is that this is a thin,
current-by-construction read of the registry, and retrying a request is
left entirely to whichever caller decides a failure is worth retrying
(doc comment; absence of any retry loop or backoff delay in the
source).

