
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes: `ExtensionUpdateCheck` owns only the
update-versus-not decision (version comparison, installability gating, and
per-extension failure classification); the URL-safety check on `publisher`
and `name` before they are spliced into a request path is delegated to
`OpenVSXClient.requireSafeComponent`, and the raw HTTP fetch and JSON decode
are delegated to `OpenVSXClient`/`BoundedBodyLoader` — this type never opens
a socket or builds a `URL` itself (`registry-lookup-by-manifest-fields`,
Overview). `must-degrade-gracefully` passes: `check(_:)` is documented and
tested to isolate one extension's lookup failure from every other
extension's result, degrading a single failed lookup to one `notCheckable`
entry rather than failing the whole call (`per-lookup-failure-isolation`,
`check-never-throws`; test `oneUnknownExtensionDoesNotFailTheCheck`).
`should-return-typed-errors` passes: every failure path is a named, typed case
— `ExtensionUpdateError.noPublisher`/`.versionNotComparable` thrown from
`update(for:)`, and `ExtensionUpdateUnavailable.Reason`'s four cases
classifying what `outcome(for:)` catches — with no unlabeled `catch {}`
that discards the error without recording a reason
(`error-classification-not-published` through
`error-classification-default-unreachable`, `failure-logged-at-debug`).
`must-unit-test-business-logic` passes: `ExtensionUpdateCheckTests.swift` runs fifteen
`@Test` functions covering the update-found path, both no-update paths
(equal and older version), both installability-refusal paths tested
directly (engine-incompatible, platform-specific), both thrown-error paths,
the whole-list `check(_:)` behavior including one failure not sinking the
batch, all four `Reason` classifications, sort order under both concurrent
and empty input, and the dotted-publisher addressing case.

