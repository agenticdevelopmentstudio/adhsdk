
- **Empty or missing input**: `send(text:attachments:)` performs no trimming and no emptiness check, so an empty `text` is forwarded to the session or queued like any other. MUST.
- **Reply with no deltas**: A `responseFinished` after no deltas yields only `draftCleared`, never an empty `messageReceived`. MUST.
- **Finish without a start**: `responseFinished` does not require a prior `responseStarted`; it commits whatever the stored draft holds, which is empty at construction. MUST.
- **Echo with nothing pending**: A `userMessage` echo while `unacknowledged` is empty (for example a session that echoes a message this bridge never sent) is ignored. MUST.
- **Completion with no matching start**: A tool `.completed` for a name with no open invocation is ignored. MUST.
- **Repeated tool name**: Two `.started` calls of one name close in start order; the second `.completed` closes the second invocation. MUST.
- **Failure with no pending send**: `turnFailed` before any send yields `draftCleared` and `transportError` only, because neither `unacknowledged` nor `lastLocalID` exists. MUST.
- **Failure after the echo was resolved**: `turnFailed` after `userMessage` has already removed the pending id falls back to `lastLocalID`, which is retained past acknowledgement for this reason. When several sends are in flight the most recent id is used, not the id of the turn that failed. MUST.
- **Boundary — queue depth**: `queuedSends` has no maximum size. Three sends during one turn release one text per `.ready`. MUST.
- **Ready never arrives**: The queue is only released by `.ready`. A session that fails a turn and never reports `.ready` leaves queued texts held and `isResponding` set. The component has no timeout or retry. MUST.
- **Send after a terminal state**: After `closed` or `failed`, `isResponding` is false, so a later send is forwarded straight to the session; the component does not refuse sends on a closed session. SHOULD be treated as the session's concern, since `ChatSession` documents no behavior for it.
- **Attachments**: Attachments are dropped without any signal to the caller; the text is still sent. MUST (deliberate, per the source comment).
- **Concurrent access**: Calls from several tasks, and the pump task, are serialised by the actor. Two sends racing are ordered by actor entry, and each receives its own `localID`. MUST.
- **Backpressure**: The inbound buffer is unbounded, so a consumer that reads slowly accumulates events in memory rather than losing them. MUST.
- **Cancellation**: The component takes no part in task cancellation. `interrupt()` is the only mid-turn control: it fails each queued send, drops their ids from `unacknowledged`, clears the queue, then defers to `session.interrupt()`. MUST.
- **Interrupt with sends queued**: Every queued message gets a failure line saying it was not sent, and none of them can be matched to a later echo. The send already in flight is not failed by the interrupt; the session decides how that turn ends. MUST.
- **Error states — dependency failure**: A failed turn or failed session is surfaced through `messageFailed` and `transportError` as described above; nothing is swallowed. The component itself has no network, file or process dependency.
- **Offline or disconnected state**: Not applicable to this component directly — it performs no I/O. A disconnected transport appears to it only as `ChatSessionState.failed` or `turnFailed` from the session, both handled above.

