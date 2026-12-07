**Decision**: The client takes a transport protocol with three members instead of a URL or an HTTP session.
**Rationale**: Rooster's app reaches the daemon over XPC in normal use and over HTTP in an isolated instance, and its streams are channels in one case and SSE in the other. A transport hides that, so the screens and the chat session are written once and tested against a scripted transport.
**Approved**: pending

**Decision**: A transport returns every HTTP-shaped answer as a reply and throws only when nothing answered; the client alone turns a status into an error.
**Rationale**: Error decoding, the 404 `no_default` and 409 refusal codes, and the unreachable flag are the same for every transport, so they live in one place.
**Approved**: pending

**Decision**: The error code comes from the handlers' `error` key when a `message` is present, and from a `code` key otherwise.
**Rationale**: The handlers answer `{"error":"<code>","message":"…"}`, while the design text names the keys `error` and `code`. Accepting both costs one branch and keeps the client right whichever shape a daemon speaks.
**Approved**: pending

**Decision**: A transport failure becomes `AgentClientError(status: 0, code: "unreachable")`.
**Rationale**: The Agent panel must tell "roosterd is not running" from "no agent host" (a 404) without catching two kinds of error, and `isUnreachable` gives it one test.
**Approved**: pending

**Decision**: `send` returns when the turn is accepted, and the turn's output arrives only through `events(session:)`.
**Rationale**: The same call must work over XPC, which answers 202 and pushes envelopes on a channel, and over HTTP, where the reply is an SSE body. One path for the output means the chat session folds a single stream.
**Approved**: pending

**Decision**: `describe(tool:argumentsJSON:)` is generic and does not name the tool.
**Rationale**: A running row needs something to show before the host's own summary arrives in the `activity` event. The row already shows the tool name, and tool-specific wording belongs to the tool.
**Approved**: pending
