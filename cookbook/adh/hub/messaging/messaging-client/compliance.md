
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | failed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

`should-separate-ui-logic-and-data` is `partial`: `MessagingDataSource` cleanly isolates every network call
behind a protocol `MessagingTopic` depends on but never implements, but `MessagingModels.swift`'s
`MessagingTemplate.placeholders` reaches back into `MessagingTopic.placeholders(in:)` — a model
type calling into its own controller type, the inverse of the usual dependency direction, even
though the source's own comment shows this was a deliberate choice to share one regex rather than
duplicate it. `must-unit-test-business-logic` passes: `MessagingTopicTests.swift` exercises every operation
with a fake data source, including the subject-only-placeholder regression, both provider-status
banners, every send validation path, and the log list/detail/not-found paths. `explicit-error-
handling` passes: every throwing path other than `status(...)` routes through `HubError.wrap(_:)`
or a specific validation throw; the one place an error is swallowed (`status(...)`, via `try?`) is
a documented, signaled degradation (a fallback banner), not a silent loss. `must-make-user-facing-strings-localizable`
fails outright — see Localization; there is no localization mechanism anywhere in either file.
`should-retry-transient-failures` fails: neither file retries, backs off, or queues a failed call — every
`MessagingDataSource` invocation other than `status(...)` is a single `try await`/`try` that
throws straight through to the caller on any failure. `should-make-operations-safe-to-repeat` fails: nothing in
`send-invokes-data-source` attaches an idempotency key or otherwise guards against the same
`MessagingSend` being submitted twice by a retried or double-triggered save. `must-detect-corrupt-data` is
`partial`: the send path validates its own shape thoroughly before submitting (required fields,
placeholder coverage, JSON shape), but see **log-pagination** — `total` is
decoded from every log page and never checked, so a log with more entries than `logPageSize` gives
no signal that its display is incomplete.

