The source does not exist yet; every vector is derived from the design (section 6.1) and is tested against a scripted transport that records each request and replies from a queue.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-client-001 | agent-get, path-below-mount, method-names | `agent("notifications")` | One request: `GET`, path `["agent","agents","notifications"]`, no query, no body |
| agent-client-002 | agent-save, json-dialect | `saveAgent` of a definition with id `notifications` | One request: `PUT`, path `["agent","agents","notifications"]`, body the whole definition in `AgentsJSON`; returns the decoded reply |
| agent-client-003 | agent-default, error-decoding | `defaultAgent("x")`; reply 404 `{"error":"no_default","message":"No default for 'x'"}` | Throws `AgentClientError(status: 404, code: "no_default", message: "No default for 'x'")` |
| agent-client-004 | sessions-list | `sessions(agent: nil)` and `sessions(agent: "notifications")` | The first sends an empty query; the second sends `agent=notifications` |
| agent-client-005 | session-create | `createSession(agent: "notifications", title: "Chat")`; reply 201 with a session | Body `{"agent":"notifications","title":"Chat"}`; returns the decoded session |
| agent-client-006 | session-send, send-returns-on-accept, empty-success | `send` with the transport answering 202 and an empty body | Returns without a value and without trying to decode |
| agent-client-007 | permission-set | `setPermission(set: "external", tool: "hide", permission: .ask)` then the same with nil | Bodies `{"permission":"ask"}` and `{"permission":null}`; path `["agent","permissions","external","hide"]` |
| agent-client-008 | approval-resolve | `approve(id, by: "Rooster app")` and `deny(id, by: "Rooster app")` | Paths end in `approve` and `deny`; each body is `{"by":"Rooster app"}` |
| agent-client-009 | activity-list | `activity(limit: -1, agent: nil, session: s)` | Query `limit=-1` and `session=<s>`, no `agent` item |
| agent-client-010 | activity-undo, error-decoding | `undo(entry: e, caller: "Rooster app")`; reply 409 `{"error":"conflict","message":"changed since"}` | Body `{"caller":"Rooster app"}`; throws code `conflict`, status 409 |
| agent-client-011 | model-resolve, error-shape | `resolve(role: "smart")`; reply 404 | Query `role=smart`; throws status 404 |
| agent-client-012 | error-decoding | A 500 whose body is not JSON; a 400 whose body is `{"error":"bad","code":"bad_request"}` | `code` `http_500` with an empty message; code `bad_request` with message `bad` |
| agent-client-013 | error-unreachable, error-unreachable-flag | The transport throws a connection error | `AgentClientError` with status 0, code `unreachable`, `isUnreachable` true |
| agent-client-014 | error-unreachable | The transport throws `CancellationError` | `CancellationError` propagates, not wrapped |
| agent-client-015 | error-bad-reply | A 200 whose body is `[]` for a call that decodes an object | Throws status 200, code `bad_reply` |
| agent-client-016 | streams-forwarded | A transport whose `events` yields three envelopes | `client.events(session:)` yields the same three, in order |
| agent-client-017 | describe-arguments, describe-values | `describe(tool: "set_urgency", argumentsJSON: "{\"ids\":[1,2,3,4],\"urgency\":\"fyi\",\"reason\":\"r\"}")` | `ids=4 items, urgency=fyi` |
| agent-client-018 | describe-truncation, describe-empty | A 60-character string value; arguments `"[]"`; arguments `{"reason":"r"}` | The value is cut to 40 characters ending in `…`; the other two give an empty string |
