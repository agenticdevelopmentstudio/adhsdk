**Decision**: A mutating tool declares itself with `isMutating` and returns its undo as data (`ToolOutcome.inverse`) rather than a closure.
**Rationale**: An undo has to outlive the call that made it and cross a process boundary in the reply body, so it must be a `Codable` value; a closure can be neither stored nor sent. The context of the original call is dropped because the inverse names a tool and its arguments, which is all a replay needs. No artifact owns persisting or replaying it yet.
**Approved**: pending

**Decision**: `ToolPermission` stays `auto | ask | never`, `permissionDefault` is the documented default, and this ingredient does not enforce it; the host's gate does.
**Rationale**: The effective permission is the permission set's override or the tool's default, which only the host can resolve (`ai/agents/agent-host`). The host gate raises `refused`, `denied` and `approvalTimedOut` before a call reaches `run`, so the tool contract needs only the type and the three error cases. A value outside the three is refused on decode so a stored setting is never silently reinterpreted.
**Approved**: pending

**Decision**: `AgentToolError` covers only a call that could not be run (an unknown tool, arguments that are not a JSON object, or a call the host's gate refused, denied or timed out); a tool that runs and fails throws its own error, which MAY conform to `ClassifiedToolError`.
**Rationale**: The host maps the first kind to 404 and the second to 422, so a caller can tell a bad call from a failed tool. Argument refusal is client-side and sends nothing. The classification protocol is optional so a tool opts in only when undo needs to tell a vanished target from one that moved on.
**Approved**: pending

**Decision**: A remote tool ignores the `ToolCallContext` and sends the `RemoteAgentTools` caller.
**Rationale**: The host sees this process as one caller, and the transport has no field for per-agent identity, so sending the context would claim an identity the host cannot verify.
**Approved**: pending

**Decision**: The transport is injected as a closure rather than a fixed HTTP client.
**Rationale**: The same client has to run over HTTP to a daemon, over XPC and over an in-process `AgentHandlers` in tests; a closure from request to response is the narrowest seam all three fit.
**Approved**: pending

**Decision**: A missing `mutating` falls back to false, and an unknown or missing `permission` falls back to `auto`, the most permissive value, with no error.
**Rationale**: The fallbacks keep `load()` working against a host that omits a field. The `auto` fallback is a known hazard, not a feature: it fails open, and it is safe today only because nothing here enforces permissions. A port may choose `ask` instead; changing the code is pending approval.
**Approved**: pending

**Decision**: A mutating tool's inverse is data (a `ToolInvocation` naming a tool and its arguments), run later through the host, rather than a closure or an undo performed inside the tool.
**Rationale**: The inverse has to outlive the call, be stored in the activity log and be run by a later, separate request (possibly after a restart), so it must be a `Codable` value the host can replay through its own tools; the host runs it without the gate because undo is the user's action. Naming a tool lets the inverse point at a hidden undo tool the host never offers to a model, over MCP or in the tool list, so an inverse can carry guards on the state the forward change left without widening what an agent may call. As an illustration only, a host with notices might keep one undo tool that restores each notice's state, snooze time and urgency but throws a conflict when a notice has changed since; that tool belongs to the host, not to this SDK. A tool whose run changed nothing says so with `changed: false`, which keeps no-op runs out of the log.
**Approved**: pending
