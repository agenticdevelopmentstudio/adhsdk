
**Decision**: The handlers take a transport-neutral `HandlerRequest` and return a `HandlerResponse` instead of binding to an HTTP server type.
**Rationale**: The same routes are tested without a socket (the test suite calls `handle` directly) and mounted by roosterd under any prefix; the mount is the server's choice.
**Approved**: pending

**Decision**: `PUT agents/<id>` takes the id from the path and refuses a body whose `id` differs.
**Rationale**: A path is the resource identity; a mismatch is more likely a client bug than an intended rename, so it answers 400 rather than saving under either id.
**Approved**: pending

**Decision**: A non-UUID session id answers 404, not 400, and unmatched sub-paths answer 404 `No such route`.
**Rationale**: To a client, an id that cannot name a session names no session; the same 404 serves both, with the message saying which.
**Approved**: pending

**Decision**: `POST tools/<name>` accepts `arguments` as an object or as a string holding an object, and defaults `caller` to `external`.
**Rationale**: Command-line and tool-use clients often hold arguments as text; accepting both avoids a client re-encode. `external` marks a call that did not come from an agent turn, so a tool can distinguish it.
**Approved**: pending

**Decision**: A thrown `AgentToolError.invalidArguments` answers 400 `bad_request`, any other thrown `AgentToolError` answers 404 `not_found`, and any other thrown tool error answers 422 `unprocessable`.
**Rationale**: `invalidArguments` means the caller sent arguments that are not a JSON object, a client error, so 400. Any other `AgentToolError` (today only `unknownTool`) names a tool that does not exist, so 404. Any error the tool throws itself means it received a request it could not process, so 422. This is the `tools-call-tool-error` requirement.
**Approved**: pending

**Decision**: `POST tools/<name>` goes through the host's permission gate with the `external` permission set, and the tool list reports that external permission as `permission` beside the tool's `default`.
**Rationale**: An external call is as capable as an agent's, so it gets the same approval and activity log; one fixed set keeps the `caller` string a label that a client cannot use to pick a laxer set. The handler still does not read the tool's flags itself; the gate decides. This is the `tools-call-gated` requirement.
**Approved**: pending

**Decision**: A gate that does not run the tool answers 403 for `refused` and `denied` and 408 for `approvalTimedOut`, each with its own code.
**Rationale**: Refusal and denial are decisions about the caller (403); a timeout is a missing answer (408), and a client can retry it. Separate codes let `rooster mcp` tell the three apart.
**Approved**: pending

**Decision**: `RemoteAgentTools` waits 180 s for a reply, longer than the 120 s approval timeout.
**Rationale**: If the client gave up first, a request would stay pending after nobody was waiting for it; waiting longer means the host's 408 always arrives.
**Approved**: pending

**Decision**: Approval resolution is idempotent for the same answer and a conflict for the other one (409 `conflict`, or `expired` after a timeout).
**Rationale**: A retried approve from a flaky client must not fail, but approve-after-deny must never flip a decision that already released or blocked a tool.
**Approved**: pending

**Decision**: Undo answers one status and code per cause (404 `not_found`, `target_not_found`; 409 `already_undone`, `conflict`, `not_invertible`).
**Rationale**: A client shows a different message for each, and only `conflict` is worth another try, after the user looks again.
**Approved**: pending

**Decision**: The governance routes ride the existing generic route carrier and the XPC protocol version does not change.
**Rationale**: The carrier already moves any `/agent/...` route, so new routes need no new method.
**Approved**: pending

**Decision**: The tool-list `input_schema` falls back to an empty object when the stored schema text is not valid JSON.
**Rationale**: One tool with a bad schema must not make the whole list unavailable; the lossy projection is deliberate and silent in the reply.
**Approved**: pending

**Decision**: `ModelHandlers` never returns secret values and treats an absent `secrets` as "leave stored secrets alone".
**Rationale**: Secrets are write-only over this surface, so an edit of a name or role does not force the caller to resend a key it cannot read back.
**Approved**: pending

**Decision**: `AgentsJSON` is one public dialect (ISO-8601 dates, sorted keys, unescaped slashes) with a fresh coder per call.
**Rationale**: Stored rows, HTTP bodies and test fixtures read the same and a CLI client decodes identically; `JSONEncoder` and `JSONDecoder` are not `Sendable`, so sharing one instance across tasks would not compile under strict concurrency.
**Approved**: pending

**Decision**: The decoding-error description is `HandlerError.describe(_:)`, beside `HandlerError` in `HandlerRequest.swift`.
**Rationale**: Both sets must word a malformed body the same way, so there is one description function. Putting it with the request and error types both sets already use keeps `ModelHandlers` and `AgentHandlers` independent of each other, with the `decoding-error-description` wording unchanged.
**Approved**: pending

**Decision**: `POST` to the model routes calls the registry's atomic `create` and maps its `duplicate` error to 409.
**Rationale**: A separate read for an existing id followed by `upsert` (an insert-or-update) let two concurrent creates of one new id both answer 201, the later write winning silently. The registry's `create` checks and inserts in one transaction, so the handler does no read of its own and the conflict answer cannot race (`models-create-atomic`).
**Approved**: pending

**Decision**: Reset to default is a read of the default followed by an ordinary `PUT`.
**Rationale**: The daemon needs no reset verb and no extra authority; the client shows the user exactly what it will write, and a failed write leaves the stored definition untouched.
**Approved**: pending

**Decision**: The activity stream is its own route and, over XPC, its own channel.
**Rationale**: A feed has no request to answer; the same split already exists for agent turns (`events` over HTTP, `agent.event` over XPC), so clients that know one know the other.
**Approved**: pending
