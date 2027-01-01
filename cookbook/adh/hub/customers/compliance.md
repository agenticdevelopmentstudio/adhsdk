
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |

Notes: must-unit-test-business-logic passes because `CustomersTopicTests.swift`
carries meaningful, behavior-specific assertions for every requirement
described above — 9 test methods, including the decode/label-fallback,
newline-trim, duplicate-rejection, and delete-confirmation paths — though
the detail-form `HubError.conflict` fallback (`detail-save-conflict-fallback`)
is exercised only by inspection of the source's `catch` block, not by a
dedicated test, per Conformance Test Vector 020. should-separate-ui-logic-and-data
passes because all three given sources import only `Foundation` (plus
`AgenticDeveloperHubSDKHTDV` for the HTDV/Forms types) and hold no AppKit/UIKit
dependency of their own. should-return-typed-errors passes because every
`throws` boundary in these three sources is caught and converted into an
explicit `HubError` — via a specific re-mapping (`notFound`, `conflict`)
or `HubError.wrap` — with no path that drops a failure silently, per
Edge Cases' Error states. should-retry-transient-failures fails because none of the three
given sources retries a failed operation or backs off — a failed
`list`/`get`/`create`/`update`/`delete` call is reported once and left to
whatever caller invoked `child`/a save action to decide what happens
next. must-detect-corrupt-data passes because both the create and detail save
actions validate before writing — an email-format check, a
case-insensitive duplicate-email precheck on create, and a
required-email check — before ever calling `create`/`update`.
must-handle-documented-error-codes passes because `CustomersTopic` explicitly
branches on the two `HubError` cases it can act on (`notFound`,
`conflict`) and uniformly wraps every other case for the caller to
display via `HubError.message` (out of these given sources), rather than
leaving any case unhandled. must-make-user-facing-strings-localizable fails because every
user-facing string these sources produce — labels, field labels,
validation messages, and delete confirmation text — is a hardcoded
English literal with no localization key, per Localization above.
should-validate-sanitize-escape-in-order is partial: `email` receives real format validation
(the shared `emailPattern` regex, enforced both in the field spec and
implicitly by the duplicate-email comparison), but the other four fields
(`displayName`, `externalId`, `slug`, `avatarUrl`) receive no validation
or character-set restriction at all beyond the blank-to-`nil` collapse in
`other-four-fields-use-nonBlank` — `avatarUrl` in particular is never
checked to be a well-formed URL despite its name and placeholder.

