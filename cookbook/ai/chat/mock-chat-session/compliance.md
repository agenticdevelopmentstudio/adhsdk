
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

Notes: must-make-user-facing-strings-localizable fails because the default `reply`, `"This is a mock reply."`, is a hardcoded English literal with no localization mechanism (see Localization). must-unit-test-business-logic passes: `MockChatSessionTests.swift` covers every conformance vector (dev-chat-model-001 to 010), including `interrupt()`, `close()`, an empty `reply`, a non-positive `chunkSize` and a second `events()` subscription. must-detect-corrupt-data is partial because of the unsynchronized `liveTurn` access recorded under **live-turn-synchronization** — a `var` mutated and read from multiple call sites with no lock, on a type declared `@unchecked Sendable`.

`should-separate-ui-logic-and-data` passes because `MockChatSession` only scripts a canned reply as chunked response events for the chat-session contract; it does no I/O, owns no transcript state and leaves reduction of events to `ChatTranscriptReducer`.

