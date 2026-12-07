Every vector is derived from the design (sections 4.2 and 5.1) and runs against a scripted transport behind an `AgentClient`: it queues the history replies and lets the test push envelopes and feed items.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-chat-session-001 | history-order, history-messages | History with user, assistant, tool and empty assistant messages | `transcriptLoaded` is the first event and holds only the user and the non-empty assistant messages, in order |
| agent-chat-session-002 | history-activity | Three activity entries: undone, with an inverse, with none; one with `undo_of` | Rows `.undone`, `.undoable`, `.done`; the `undo_of` entry is absent |
| agent-chat-session-003 | history-approvals, history-refused-asks | One pending request; an activity entry with approval outcome `denied` and its own request id; another denied entry whose request id is the pending one's | A pending card and one denied card; the third item is dropped as a duplicate |
| agent-chat-session-004 | history-interleave | A message at 10:41, an activity row at 10:41, an approval at 10:43 and a message at 10:42 | Order: message 10:41, activity 10:41, message 10:42, approval 10:43 |
| agent-chat-session-005 | history-no-thinking | Any history | No thinking row is present |
| agent-chat-session-006 | history-failure | The approvals read throws a 500 | `transcriptLoaded` with messages and activity, then an error row with the error text |
| agent-chat-session-007 | fold-thinking, fold-thinking-finish | Envelopes `thinking_delta` "a", `thinking_delta` "b", then `text_delta` "Hi" 3 s later | `rowUpserted` thinking row, `thinkingDelta` "a", `thinkingDelta` "b", `thinkingFinished` 3, then `responseStarted`, `responseDelta` "Hi" |
| agent-chat-session-008 | fold-thinking-finish | `thinking_delta` then straight to `tool_started` | `thinkingFinished` before the tool row appears |
| agent-chat-session-009 | fold-tool-started | `tool_started` for `set_urgency` with arguments `{"urgency":"fyi","reason":"routine"}` | Activity row `.running`, summary `urgency=fyi`, reason `routine` |
| agent-chat-session-010 | fold-activity, row-ids-live | After 009, `activity` with the same `call_id`, summary "6 notices → fyi", `undoable` true, entry id E | Same row id upserted: summary "6 notices → fyi", entry id E, `.undoable` |
| agent-chat-session-011 | fold-activity | `activity` with `undoable` false | Row `.done`, not `.undoable` |
| agent-chat-session-012 | fold-activity | `activity` whose `call_id` matches no row | A new activity row with the entry's id |
| agent-chat-session-013 | fold-tool-finished | `tool_finished` with `error` "boom" on a running row | Row `.failed("boom")` |
| agent-chat-session-014 | fold-tool-finished, fold-read-tool | `tool_finished` with no error on a `.running` row; and on an `.undoable` row | The first becomes `.done` with no entry id; the second stays `.undoable` |
| agent-chat-session-015 | fold-text-after-tool | `text_delta`, `tool_started`, `tool_finished`, `text_delta` | Two assistant messages with different ids, the tool row between them |
| agent-chat-session-016 | fold-approval | `approval_requested`, then `approval_resolved` with status approved by `user` | One card id upserted `.pending`, then `.approved("user")` |
| agent-chat-session-017 | fold-usage, status-usage | `usage` 100 in 20 out, then 50 in 10 out | `usage` events with totals 100/20, then 150/30 |
| agent-chat-session-018 | fold-turn-finished, status-working | A send, then `turn_finished` | `isWorking` true from the send; after the envelope `responseFinished`, `stateChanged(.ready)` and `isWorking` false |
| agent-chat-session-019 | fold-turn-failed | After `send("snooze it")`, `turn_failed` "529 overloaded" | an error row whose detail is `.retry("snooze it")`, then `turnFailed`, then `stateChanged(.ready)` |
| agent-chat-session-020 | fold-turn-failed | `turn_failed` before this session sent anything | An error row with no retry detail |
| agent-chat-session-021 | fold-turn-start-state | `tool_started` while `.ready`, with no send | `stateChanged(.responding)` first |
| agent-chat-session-022 | feed-undone, feed-recorded-ignored, feed-other-sessions | Feed items: `undone` for entry E of this session; `recorded` for another entry; `undone` for another session | Only E's row is upserted, `.undone`; the others change nothing |
| agent-chat-session-023 | send-empty | `send("  ")` | No request, no event |
| agent-chat-session-024 | send-flow, send-failure | `send("hi")` succeeds; then `send("x")` with the client throwing | `userMessage`, `.responding`, request made; then an error row with `.retry("x")` and `.ready` |
| agent-chat-session-025 | status-fields, status-changes, status-waiting | Two undoable rows, one undone, one pending card | `changes` 2, `waitingForApproval` 1, `startedAt` the session's `createdAt` |
| agent-chat-session-026 | reload | A reconnect with `reload()` while a row is `.running` | A new `transcriptLoaded`; the stored history replaces the running row |
| agent-chat-session-027 | close | `close()` twice | The stream finishes once; no error |
| agent-chat-session-028 | row-upsert, status-changes | A loaded session with one undoable row; `upsert` of that row set `.undone` | `rowUpserted` with the `.undone` row; `changes` drops to 0 |
| agent-chat-session-029 | approval-apply, status-waiting | A pending card; `apply` of the request approved by `user` | `rowUpserted` with the card `.approved(by: "user")`; `waitingForApproval` 0 |
| agent-chat-session-030 | fold-turn-failed | A loaded history ending with the user message "from the cli"; `turn_failed` "boom" with no send | An error row whose detail is `.retry("from the cli")`; `turnFailed` retryable |
| agent-chat-session-031 | fold-turn-failed | `send("snooze it")`, `turn_finished`, then `turn_failed` with no send | An error row with no retry detail |
| agent-chat-session-032 | turn-failed-reread, fold-turn-failed | A loaded, empty session; another client's message "from the cli" is stored; `turn_failed` arrives | A new `transcriptLoaded` holding "from the cli", then an error row whose detail is `.retry("from the cli")` |
