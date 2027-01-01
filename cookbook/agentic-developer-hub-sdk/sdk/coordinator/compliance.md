
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-define-retention-period ([adc.guideline.implementing.data.data-retention-and-deletion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6d8ae093-8610-468b-932a-be2fb19eb260)) | passed | Privacy and Data |

`should-return-typed-errors` is partial: in-band SSE errors, conversation
creation failures, and stream-transport failures each surface as a typed
`InboundEvent` or thrown `PersonaChatError`, but the outbound message
body's encoding failure is swallowed by `try?` with no error path (see
the open question on message-encode-failure-swallowed), and several
malformed-payload cases — an undecodable SSE block, an unmatched
`tool_call_completed` — are dropped silently by design rather than
surfaced as an error. `must-degrade-gracefully` passes: every one of those
malformed-input paths degrades to "drop the block and keep streaming"
rather than crashing or corrupting the transcript. `should-fail-gracefully-in-production-loudly-in-debug` is
partial because of the open question on concurrent-turns:
`TurnControl` tracks only one in-flight task, so
overlapping `send()` calls can leave a turn `destroy()` cannot cancel, and
`ensureConversation()`'s reentrant check can create two orphaned server-side
conversations. `should-separate-ui-logic-and-data` passes: the coordinator holds no
history, no prompt assembly, and no credentials, delegating all three to
adh and the injected `Authorize` closure. `must-unit-test-business-logic` passes: pcc-001 to pcc-020 are backed by `PersonaChatCoordinatorTests.swift` and pcc-021 to pcc-033 by `PersonaChatCoordinatorConformanceTests.swift` (SSEParser tests, a `URLProtocol`-stubbed `urlSessionAuthorize` test, and the option, destroy and tool-correlation edges). Nothing in the repo exercises the concurrent-`send()` scenario above, which stays an open question rather than a vector.
`must-require-tls-1-2-minimum` is partial: requests go through the caller's
`Authorize` closure and whatever `baseURL` scheme the host configures, but
the source never checks that `baseURL` uses `https`, so an `http://` base
would be sent unencrypted with no warning from the coordinator.
`should-collect-only-what-is-needed` and `must-define-retention-period` pass: the coordinator
holds no history and retains nothing beyond the active turn and the cached
conversation id.

