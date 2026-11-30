
- **Nil cursor (first sync).** Input: `pull(cursor: nil, limit: N)`. The
  `cursor` query item is omitted entirely rather than sent as an empty or
  placeholder value. MUST — `pull-cursor-omitted-when-nil`,
  `ADHSyncAPITests.pullFirstSync`.
- **Empty-string cursor.** Input: `pull(cursor: "", limit: N)`. Because
  `""` is non-`nil`, it is sent as `cursor=` (an empty query value) rather
  than being treated as equivalent to `nil`. Current behavior —
  `pull-cursor-query-item-verbatim`; a port MAY treat `""` as `nil`.
- **Non-positive or oversized `limit`.** Input: `limit` of `0`, a negative
  number, or `Int.max`. `pull` performs no local validation or clamping;
  `String(limit)` is sent to the server unmodified, and any resulting
  rejection surfaces through the ordinary status-mapping path
  (`maps-other-status-to-http`). Current behavior of
  `pull-limit-query-item`; no client-side bound exists in the source, and a port MAY clamp.
- **Concurrent calls on one instance.** Two or more `pull`/`push` calls
  issued concurrently on the same `ADHSyncAPI` value proceed independently;
  `ADHSyncAPI` has no shared mutable state to race on, and it enforces no
  ordering between the calls' completions. MUST — `no-internal-serialization`.
- **Missing or revoked credential.** Input: `credentials.currentCredentials()`
  returns `nil` (no token available), or returns a token the server no
  longer honors. The former sends the request unauthenticated; the latter
  is indistinguishable from any other `401` at this layer — both resolve
  through the server's response, mapped to `Failure.unauthorized`. MUST —
  `unauthenticated-when-absent`, `maps-401-to-unauthorized`.
- **Resync required.** Input: server responds `410`. `pull`/`push` throw
  `Failure.resyncRequired` and perform no local resync themselves — that
  policy belongs to the caller (the `SyncEngine` in [adhsdk.ingredient.data.sync.offline-sync-client](cookbook:d3a0b65f-92c0-43c1-b04c-77638eb72044)).
  MUST — `maps-410-to-resync-required`.
- **Unreachable server / offline device.** Input: `session.data(for:)`
  throws (verified in source with `URLError(.notConnectedToInternet)`).
  The call throws `Failure.transport(String(describing: error))`; no retry
  is attempted by `ADHSyncAPI` itself. MUST —
  `maps-transport-errors`, `ADHSyncAPITests.transportFailureMapping`.
- **Task cancellation mid-request.** Input: the calling `Task` is cancelled
  while `session.data(for:)` is in flight. `URLSession` surfaces this as a
  thrown error (typically `URLError(.cancelled)`), which `pull`/`push` catch
  through the same generic `catch` as any other transport error and
  rethrows as `Failure.transport(String(describing: error))`; a caller
  cannot distinguish a user-cancelled request from any other transport
  failure except by inspecting that description string, which is not
  documented as a stable format. Current behavior — `maps-transport-errors`
  (the same code path; see the cancellation Design Decision for why it is
  not a distinct `Failure` case).
- **Non-HTTP response.** Input: the `URLResponse` returned by
  `session.data(for:)` cannot be cast to `HTTPURLResponse`. `pull`/`push`
  throw `Failure.transport("non-HTTP response")`. MUST —
  `maps-non-http-response`.
- **Stream closed by the server.** Input: the connection ends after the last event with no terminal event. `stream(deviceId:)` finishes cleanly; reconnecting is the caller's policy. MUST — `stream-clean-finish`.
- **A long-lived stream.** Input: the server keeps the connection open for minutes and sends `stale` blocks as changes land. Each signal is yielded when its block's blank line arrives, not when the server hangs up; reading lines through a reader that drops empty lines would deliver nothing until the close. MUST — `stream-signals`.
- **Stream ends mid-block.** Input: the last event has no trailing blank line. The reader's `finish()` flushes it. MUST — `stream-signals`, `reader-finish`.
- **A line or a CRLF split across chunks.** Input: `event: st` then `ale\n\n`, or `event: stale\r` then `\n...`. The reader holds the partial line and the trailing CR between calls, so the line is read whole and the CRLF is one break. MUST — `reader-feed-text`.
- **Unknown stream events and comments.** Input: `:ping` comments, `event: other`, `data:` lines. None yields a signal. MUST — `reader-flush`, `reader-field-parse`.
- **Stream consumer cancelled.** Input: the consuming task is cancelled mid-read. The request task is cancelled and the stream finishes without an error. MUST — `stream-cancellation`, `stream-errors`.
- **Non-200 stream status.** Input: a `204` or `503` from `/sync/stream`. Both throw (`Failure.http`), because only `200` is success for the stream. MUST — `stream-status-mapping`.
- **Error body on a non-2xx, non-401, non-410 status.** Input: a `503`
  response body carrying a structured JSON error (as in
  `ADHSyncAPITests.errorMapping`'s `{"error":{"message":"x"}}` fixture).
  `Failure.http(503)` carries only the status code; the body is never read
  for these statuses. MUST — `maps-other-status-to-http`.

