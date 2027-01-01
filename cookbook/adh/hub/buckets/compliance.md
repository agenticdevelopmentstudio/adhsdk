
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |

Notes: must-unit-test-business-logic passes because `BucketsTopicTests.swift` carries
meaningful, behavior-specific assertions for every level, form, and error
path described above — 15 test methods, including the decode-defaults,
table-name-derivation, and duplicate-rejection paths — though the
server-`HubError.conflict` fallback branches (`create-bucket-conflict-fallback`,
`create-table-conflict-fallback`) are exercised only by inspection of the
source's `catch` blocks, not by a dedicated test, per Conformance Test
Vectors 011 and 021. should-separate-ui-logic-and-data passes because all three given
sources import only `Foundation` (plus `AgenticDeveloperHubSDKHTDV` for the HTDV/
Forms types) and hold no AppKit/UIKit dependency of their own.
should-return-typed-errors passes because every `throws` boundary in these
three sources is caught and converted into an explicit `HubError` (via a
specific re-mapping or `HubError.wrap`), per
`every-other-thrown-error-is-wrapped-not-swallowed`. should-retry-transient-failures fails
because none of the three given sources retries a failed operation or
backs off — a failed `list`/`get`/`create`/etc. call is reported once and
left to whatever caller invoked `child`/a save action (the HTDV
Engine recipe's `HTDVController.retry()`/`FormState.save()` re-invocation
lives one layer up, outside these three sources) to decide what happens
next. must-detect-corrupt-data passes because both create-and-edit paths validate
before writing — case-insensitive duplicate names, a derived-SQL-name
usability check, and a required-name check — and the custom `Bucket`
decoder defensively defaults missing `kind`/`metadata`/`createdAt`/
`updatedAt` rather than failing decode outright.
must-handle-documented-error-codes passes because `BucketsTopic` explicitly branches
on the two `HubError` cases it can act on (`notFound`, `conflict`) and
uniformly wraps every other case for the caller to display via
`HubError.message` (out of these given sources), rather than leaving any
case unhandled. must-make-user-facing-strings-localizable fails because every user-facing
string these sources produce — labels, sublabels, validation messages,
and delete confirmation text — is a hardcoded English literal with no
localization key, per Localization above. should-validate-sanitize-escape-in-order passes
because `tableName(from:)` reduces arbitrary user input to a
character set restricted to ASCII letters, digits, and single-underscore
separators before it is ever posted as `sqlTableName`, and every save
action trims and length-checks (for emptiness) the raw name before use —
though see the `table-name-length-unbounded` requirement under
Edge Cases.

