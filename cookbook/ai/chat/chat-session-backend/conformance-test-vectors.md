
Vectors are derived from `ChatSessionBackendTests`, which drives the component with a hand-scripted `ChatSession` and reads `inboundEvents` to its end. Persona is `persona` and the local user is `me`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-session-backend-001 | response-start-resets-draft, delta-accumulates-into-draft, response-finish-commits-message | Session emits `responseStarted("a1")`, `responseDelta("a1", "Hel")`, `responseDelta("a1", "lo")`, `responseFinished("a1", nil)` | Events include `draftUpdated` with "Hel", `draftUpdated` with "Hello", and `messageReceived` from `persona` with "Hello", with that message before the final `draftCleared` (`replyAccumulates`) |
| chat-session-backend-002 | send-returns-local-id, send-forwards-when-idle, user-message-resolves-echo | `send(text: "hi", attachments: [])`, then session emits `userMessage` with id `srv-1` | The session received exactly `["hi"]`; events are exactly `messageAccepted(localID, srv-1)` then `messageDelivered(srv-1)`, with no `messageReceived` (`sendAndEcho`) |
| chat-session-backend-003 | transcript-replay | Session emits `transcriptLoaded` with a user message "q" (id 1) and an assistant message "a" (id 2) | Events are `messageReceived` from `me` with "q", then `messageReceived` from `persona` with "a" (`transcriptLoaded`) |
| chat-session-backend-004 | tool-start-invokes-command, tool-complete-closes-oldest, tool-complete-without-open-ignored | Session emits `toolCall(search, started)`, `toolCall(search, completed)`, `toolCall(other, completed)` | Events are `commandInvoked` for "search" then `commandCompleted` with `ok` true; the unmatched "other" completion yields nothing (`toolPhases`) |
| chat-session-backend-005 | turn-failed-reporting, turn-failed-target-selection | `send("hi")` returns a `localID`, then session emits `turnFailed(ChatError("boom"))` | Events are exactly `draftCleared`, `messageFailed(localID, "boom")`, `transportError("boom")` (`failedTurn`) |
| chat-session-backend-006 | state-failed | Session emits `stateChanged(.failed(ChatError("down")))` | Events are exactly `statusChanged` with nil status, then `transportError("down")` (`sessionFailed`) |
| chat-session-backend-007 | send-queues-when-responding, queue-drains-one-per-ready | Three sends "one", "two", "three", then session emits one `.ready` | After the three sends the session has received `["one"]`; after one `.ready` it has received `["one", "two"]` (`queuedSendsDrainOnePerReady`) |
| chat-session-backend-008 | queue-drains-one-per-ready, state-responding | Three sends, then session emits `.ready`, `.responding`, `.ready` | The session has received `["one", "two", "three"]`, in order (`eachReadyReleasesNext`) |
| chat-session-backend-009 | interrupt-clears-queue | Sends "one" and "two", `interrupt()`, then session emits `.ready` | `session.interrupts` is 1 and the session has received only `["one"]` (`interruptDropsQueue`) |
| chat-session-backend-010 | clear-forwards | `clear()` | `session.clears` is 1 (`clearForwards`) |
| chat-session-backend-011 | close-forwards, stream-ends-with-session | `close()`, then iterate `inboundEvents` | `session.closes` is 1 and iteration ends with zero events (`closeEndsStream`) |
| chat-session-backend-012 | widgets-refused, unsupported-operation-description | `submitWidgetResponse(...)` with any response | Throws `ChatSessionBackend.UnsupportedOperation` (`widgetsUnsupported`) |
| chat-session-backend-013 | typing-is-noop | `setLocalTyping(true)` then `setLocalTyping(false)` | Neither throws and `inboundEvents` yields no event (`typingNoOp`) |
| chat-session-backend-014 | response-finish-empty-draft | Session emits `responseStarted("a1")` then `responseFinished("a1", nil)` with no deltas | Events include `statusChanged` with a status, then `draftCleared`, and no `messageReceived` (no test asserts this; derived from the source) |
| chat-session-backend-015 | attachments-dropped, send-never-throws | `send(text: "hi", attachments: [anyAttachment])` | Returns a `localID` without throwing and the session receives `["hi"]` (no test asserts this; derived from the source) |

