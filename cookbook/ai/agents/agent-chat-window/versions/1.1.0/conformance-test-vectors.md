Vectors are derived from the design (section 4.3) and mockup 3. The status and model texts run against the pure helpers with a fixed locale (`en_US`) and time zone; the session choice and the lazy session run against a scripted transport. Each is a test named by its number: 001–010 in `AgentChatStatusTextTests.swift`, 011–017 in `LazyAgentChatSessionTests.swift`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| agent-chat-window-001 | status-idle, status-time | Started 10:41, 2 changes, 1 waiting, usage 1234 in 340 out, not working | `Session started 10:41 AM · 2 changes · 1 waiting for approval · 1.2k in · 340 out` |
| agent-chat-window-002 | status-idle | 1 change, no waiting, no usage | `Session started 10:41 AM · 1 change` |
| agent-chat-window-003 | status-idle | No start, 1 waiting | `1 waiting for approval` |
| agent-chat-window-004 | status-working | Working, usage 1234/340 | `Working… · 1.2k in · 340 out` |
| agent-chat-window-005 | status-working | Status not working, view model responding | `Working…` |
| agent-chat-window-006 | status-hidden | No status, not responding; a status with nothing in it | nil |
| agent-chat-window-007 | status-tokens | 999, 1000, 1234, 12 345, 1 250 000 | `999`, `1k`, `1.2k`, `12.3k`, `1.3M` |
| agent-chat-window-008 | config-bar-role, model-name | Role `default`, entries: disabled A holding it, enabled B holding it | `Model: Default · B`; model name `B` |
| agent-chat-window-009 | config-bar-role | Role nobody holds | `Model: Default · none`; no model name |
| agent-chat-window-010 | config-bar-config, config-bar-loading | Config selector of an enabled, a disabled and a missing entry; no agent | `Model: A`, `Model: A (disabled)`, `Model: Removed model`, `Model: —` |
| agent-chat-window-011 | opening-session | Sessions: an older chat, a newer `Arrival: …` session, a session of another agent | The older chat |
| agent-chat-window-012 | no-session-on-open | No sessions; only arrival sessions | nil |
| agent-chat-window-013 | lazy-first-send | A lazy session; `send("hi")` | `stateChanged(.responding)` first, then a `POST agent/sessions` titled `Chat`, the transcript, `userMessage` "hi", and a `POST …/messages` |
| agent-chat-window-014 | lazy-create-failure | Creating fails with a 500 | An error row with `.retry("hi")`, then `stateChanged(.ready)`; a second send creates again |
| agent-chat-window-015 | lazy-ignores-concurrent-send | Two sends before the create answers | One `POST agent/sessions` |
| agent-chat-window-016 | no-session-on-open | Before any send | `transcriptLoaded([])` and `stateChanged(.ready)`; no request |
| agent-chat-window-017 | lazy-forward | A lazy session opened on an existing session; an upserted card | The session's transcript, then the card |
| agent-chat-window-018 | host-reload, lazy-forward | `reload()` on an opened session, then on a lazy session before any send | The history is read again and a new transcript shown; the unsent one makes no request |
