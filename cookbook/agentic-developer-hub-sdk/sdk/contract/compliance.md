
| Check | Status | Category |
|---|---|---|
| if-frontmatter-complete ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-behavioral-requirements ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-test-vectors ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-platform-notes ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-design-decisions ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-compliance ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| if-change-history ([adc.guideline.cookbook.authoring.ingredient-formatting](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2c5ee8e0-9da5-4b44-9f87-51962abe76ab)) | passed | artifact-formatting |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

`must-unit-test-business-logic` is `partial`: the web conformance tests
(`packages/web/packages/chat/src/runtime/__tests__/contractConformance.test.ts`) cover 16 of the 22 vectors, chat-contract-013 across a refill included,
through `DefaultOrchestrator`, `ScriptedBackend` and `ShuffleBag`. Skipped: chat-contract-001, 002, 004, 005, 011
and 017 are apple-only (the web `ScriptedBackend` has no script/start timing, and web has no `statusChanged` or
`ChatStatusKind`). On apple, most types here are pure protocols/interfaces
with nothing to unit-test directly; only `ScriptedBackend`, the one concrete
conformer specified here, has direct tests (`ScriptedBackendTests`, `SDK/Tests/AgenticDeveloperHubSDKTests/Chat/ScriptedBackendTests.swift`), while
several of the contract's other invariants (draft replace, status
out-of-band, command in-place update, orphan-result drop) are corroborated
only through `ObservableChatViewModelTests` (`SDK/TestsUI/AgenticDeveloperHubSDKUITests/Chat/ObservableChatViewModelTests.swift`), which tests the `ObservableChatViewModel` conformer.
`should-return-typed-errors` is `partial`: `Backend`/hook/permission methods are
either fallible or answer with an explicit `HookDecision.block(reason:)`, but
`ScriptedBackend.replay` swallows a `Task.sleep` cancellation error via
`try?` rather than propagating or logging it (accepted in Design Decisions). `should-fail-gracefully-in-production-loudly-in-debug` is `partial`:
failures are always signaled (`transportError`, `messageFailed`,
`HookDecision.block`), but no retry, backoff, or reconnection policy is
defined at this layer — each `Backend` conformer owns that decision.

