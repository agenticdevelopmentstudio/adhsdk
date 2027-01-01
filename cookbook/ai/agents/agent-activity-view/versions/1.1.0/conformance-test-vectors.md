Vectors are derived from the design (section 5) and mockup 4 and test `AgentActivityRowModel` and the controller over a scripted transport. Dates are in a fixed calendar and time zone. Each is a test named by its number: 002–014, 017, 018 and 020 in `AgentActivityRowModelTests.swift`, 001, 015–019 and 021 in `AgentActivityViewControllerTests.swift`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-activity-view-001 | load-all, order | A log of three entries at 10:41, 10:43 and 10:40 today | The table lists 10:43, 10:41, 10:40 |
| agent-activity-view-002 | undo-entries-hidden | An entry with `undo_of` set | It is not listed; the entry it undid shows `Undone` |
| agent-activity-view-003 | time-today, time-older | An entry at 10:43 today; an entry from three days ago | `10:43`; a short date and time; both tooltips show the full date |
| agent-activity-view-004 | by-cell, filter-actor | Entries with actors agent, external, user; the `External` segment | Only the external entry; its By cell reads `External` |
| agent-activity-view-005 | search-match, search-and-filter | Search `  SLACK `; entries mentioning Slack in a summary, a reason and a caller | All three match; with the `You` segment only the user entry matches |
| agent-activity-view-006 | change-second-line | Agent entry, tool `update_overrides`, approval approved by `user`, reason "you asked for CI failures to be full screen" | Line two: `approved by you · “you asked for CI failures to be full screen”` |
| agent-activity-view-007 | change-second-line | External entry, caller `mcp-client`, reason "user is presenting" | `mcp-client · “user is presenting”` |
| agent-activity-view-008 | change-second-line | User entry, caller `rooster-cli`, no reason, labels mapping it to `rooster CLI` | `rooster CLI` |
| agent-activity-view-009 | change-second-line | Agent entry, trigger `notice`, reason "CI failure on main" | `on arrival · “CI failure on main”` |
| agent-activity-view-010 | change-second-line, change-no-reason-text | Agent entry with no approval, no trigger, nil reason | No second line |
| agent-activity-view-011 | change-second-line | Agent entry, approval denied by `user`, no inverse | `denied by you`; the trailing cell is `—` |
| agent-activity-view-012 | change-second-line | Approval outcome `expired` | `expired` |
| agent-activity-view-013 | undo-button, undone-label, dash | Entries: with inverse; undone by an undo entry whose caller is `rooster-cli`; with no inverse | `Undo`; `Undone` with tooltip `Undone by rooster CLI at <time>`; `—` |
| agent-activity-view-014 | undone-label | Undone entry whose undoing entry is not held | Tooltip `Undone <time>` |
| agent-activity-view-015 | undo-call, live-feed | Press Undo; the client answers an `UndoResult` | Called with caller `Rooster app`; the button is disabled meanwhile; the row then shows `Undone` |
| agent-activity-view-016 | undo-refusals | Undo refused with 409 `already_undone`, 409 `conflict`, 409 `not_invertible`, 404 `target_not_found`, 404 `not_found`, 500 | The cell shows `Already undone`, `Changed since — not undone`, `Can't be undone`, `The notice is gone`, `The notice is gone`, the error description; after 4 s it returns to the row's state; after `already_undone` and `conflict` the log reloads |
| agent-activity-view-017 | live-feed, feed-after-load | A `recorded` item arrives during a load; an `undone` item for a listed entry arrives later | The recorded entry appears after the load in time order; the undone entry's row shows `Undone` |
| agent-activity-view-018 | empty-state, empty-vs-filtered | An empty log; then a log whose entries are all hidden by `You` | The `Nothing yet.` text; then `No matching changes.` |
| agent-activity-view-019 | unavailable, reload-on-key | The first load throws unreachable; the window becomes key and the load succeeds | The unavailable text; then the table |
| agent-activity-view-020 | labels-default | Default labels | A caller unchanged; `notice` reads `on arrival`; any other trigger yields no part |
| agent-activity-view-021 | filter-keeps-load | Change the segment | No load request is made |
| agent-activity-view-022 | host-reload | A load, then the daemon holds one more entry and the host calls `reload()` | The table shows both entries, newest first |
