### Transport

- **transport-protocol**: `AgentTransport` MUST be a `Sendable` protocol with exactly three requirements: `request(method: String, path: [String], query: [String: String], body: Data?) async throws -> AgentTransportReply`, `events(session: UUID) -> AsyncStream<AgentEnvelope>` and `activityFeed() -> AsyncStream<ActivityFeedItem>`.
- **reply-shape**: `AgentTransportReply` MUST be a public `Sendable` struct of `status: Int` and `body: Data`, with a public memberwise initializer.
- **path-below-mount**: A request's `path` MUST be the route's segments below the mount point, with no slash in any segment and no percent-encoding, for example `["agent","agents","notifications"]` or `["models","resolve"]`. The transport joins and encodes them and adds the mount.
- **method-names**: `method` MUST be one of `GET`, `POST`, `PUT` and `DELETE`, in upper case.
- **transport-does-not-interpret**: A transport MUST return every HTTP-shaped answer, including 4xx and 5xx, as a reply; it MUST throw only when no answer could be obtained (the daemon is unreachable, the connection dropped). It MUST NOT decode the body.
- **events-per-session**: `events(session:)` MUST yield only the envelopes of that session, as they happen, with no replay, and MUST finish when the consumer cancels or the connection ends.
- **activity-feed-all**: `activityFeed()` MUST yield every `ActivityFeedItem` the host records or undoes, for every session, as they happen, with no replay, and MUST finish when the consumer cancels or the connection ends.
- **send-returns-on-accept**: For `POST sessions/<id>/messages`, a transport MUST return as soon as the host has accepted the turn, with status 200 (an HTTP stream whose body the transport does not wait to read) or 202 (XPC); the turn's envelopes reach the caller through `events(session:)`, not through the reply body.

### The client

- **client-type**: `AgentClient` MUST be a `final class` that is `Sendable`, created with `init(transport: any AgentTransport)`.
- **client-stateless**: The client MUST keep no cache and no mutable state, so every call asks the transport again.
- **streams-forwarded**: `events(session:)` and `activityFeed()` on the client MUST return the transport's streams unchanged.
- **json-dialect**: Request bodies MUST be encoded, and reply bodies decoded, with `AgentsJSON` (ISO-8601 dates, sorted keys, unescaped slashes).
- **success-statuses**: A reply whose status is 200, 201, 202 or 204 MUST count as success; any other status MUST throw an `AgentClientError`.
- **empty-success**: A method with no result (`interrupt`, `send`, `approve` on a 202) MUST succeed on a success status with an empty body and MUST NOT try to decode it.

### Agents and sessions

- **agents-list**: `agents()` MUST `GET ["agent","agents"]` and return `[AgentDefinition]`.
- **agent-get**: `agent(_ id: String)` MUST `GET ["agent","agents",id]` and return the `AgentDefinition`.
- **agent-save**: `saveAgent(_ agent: AgentDefinition)` MUST `PUT ["agent","agents",agent.id]` with the whole definition as the body and return the definition the host saved.
- **agent-default**: `defaultAgent(_ id: String)` MUST `GET ["agent","agents",id,"default"]` and return the `AgentDefinition`; a 404 with code `no_default` MUST throw an `AgentClientError` carrying that code.
- **sessions-list**: `sessions(agent: String?)` MUST `GET ["agent","sessions"]`, sending `agent` as a query item only when it is given, and return `[AgentSessionInfo]`.
- **session-get**: `session(_ id: UUID)` MUST `GET ["agent","sessions",id]` and return the `AgentSessionDetail`.
- **session-create**: `createSession(agent: String, title: String)` MUST `POST ["agent","sessions"]` with `{"agent":…,"title":…}` and return the created `AgentSessionInfo`.
- **session-send**: `send(session: UUID, text: String)` MUST `POST ["agent","sessions",id,"messages"]` with `{"text":…}` and return when the host accepts the turn (see **send-returns-on-accept**).
- **session-interrupt**: `interrupt(session: UUID)` MUST `POST ["agent","sessions",id,"interrupt"]`.

### Tools, permissions and approvals

- **tools-list**: `tools()` MUST `GET ["agent","tools"]` and return the tool infos (`name`, `description`, `input_schema`, `permission`, `default`, `mutating`) in the host's order.
- **permissions-list**: `permissions(set: String)` MUST `GET ["agent","permissions",set]` and return `[ToolPermissionInfo]`; `set` is an agent id or `external`.
- **permission-set**: `setPermission(set:tool:permission:)` MUST `PUT ["agent","permissions",set,tool]` with `{"permission":"auto"|"ask"|"never"}`, or `{"permission":null}` (the key present, the value null) when the permission is nil, and return the tool's updated `ToolPermissionInfo`.
- **approvals-list**: `approvals()` MUST `GET ["agent","approvals"]` and return the pending `[ApprovalRequest]`.
- **approval-get**: `approval(_ id: UUID)` MUST `GET ["agent","approvals",id]` and return the `ApprovalRequest`.
- **approval-resolve**: `approve(_ id: UUID, by: String)` and `deny(_ id: UUID, by: String)` MUST `POST ["agent","approvals",id,"approve"]` or `…"deny"` with `{"by":…}` and return the resulting `ApprovalRequest`.

### Activity and models

- **activity-list**: `activity(limit: Int, agent: String?, session: UUID?)` MUST `GET ["agent","activity"]` with `limit` always sent (-1 means every entry) and `agent` and `session` sent only when given, and return `[ActivityEntry]`, newest first, as the host answers.
- **activity-undo**: `undo(entry: UUID, caller: String)` MUST `POST ["agent","activity",id,"undo"]` with `{"caller":…}` and return the `UndoResult`.
- **model-resolve**: `resolve(role: String)` MUST `GET ["models","resolve"]` with `role` as a query item and return the `ModelEntry`; a 404 MUST throw an `AgentClientError` with status 404.
- **models-list**: `models()` MUST `GET ["models"]` and return `[ModelEntry]`.

### Errors

- **error-shape**: `AgentClientError` MUST be a `struct` that is an `Error`, `Equatable` and `Sendable`, with `status: Int`, `code: String` and `message: String`.
- **error-decoding**: For a non-success reply the client MUST read the body as a JSON object. When it has a `message` string, `code` MUST be its `error` string and `message` its `message`. When it has no `message` but has a `code` string, `code` MUST be that and `message` its `error` string. A body that is not such an object MUST give code `http_<status>` and an empty message.
- **error-description**: `AgentClientError` MUST describe itself, through `LocalizedError.errorDescription`, as its message, and when the message is empty as its code.
- **error-unreachable**: When the transport throws, the client MUST throw `AgentClientError(status: 0, code: "unreachable", message: <the error's localized description>)`, except for `CancellationError`, which MUST propagate unchanged.
- **error-unreachable-flag**: `AgentClientError` MUST expose `isUnreachable`, true exactly when `status` is 0 and `code` is `unreachable`.
- **error-bad-reply**: A success reply whose body does not decode as the expected type MUST throw `AgentClientError(status: <the status>, code: "bad_reply", message: <the decoding error's description>)`.

### Describing a tool call

- **describe-signature**: `AgentClient.describe(tool: String, argumentsJSON: String) -> String` MUST be a pure `static` function.
- **describe-arguments**: It MUST parse `argumentsJSON` as a JSON object, drop the `reason` key, and render every other key in sorted order as `key=value`, joined with `, `.
- **describe-values**: A string value MUST be shown as is, a number or boolean as its JSON literal, null as `null`, an array of three or fewer scalars as its elements joined with `, ` inside brackets and any other array as `<N> items`, and an object as `{…}`.
- **describe-truncation**: Any value longer than 40 characters MUST be cut to 40 characters and end in `…`; the whole summary MUST be cut to 120 characters and end in `…`.
- **describe-empty**: Arguments that are not a JSON object, that are empty, or that hold only `reason` MUST give the empty string.
- **describe-ignores-tool**: The summary MUST NOT include the tool name; the row shows it separately. The `tool` parameter exists so a later host can tailor the summary per tool.

### Concurrency and side effects

- **concurrency-sendable**: Every method MUST be callable from any task, with no ordering between concurrent calls.
- **no-side-effects**: Apart from what the transport does, the client MUST perform no file, database, secure-storage, logging or network access.
