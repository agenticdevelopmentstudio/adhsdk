### Construction

- **init-signature**: `AgentChatViewController` MUST be created with `init(client: AgentClient, agentId: String, title: String, emptyState: ChatEmptyState, caller: String, onOpenSettings: @escaping () -> Void)`, where `caller` defaults to `Agent Chat`, and MUST own no data and no action beyond these and the three host calls `showNewSession()`, `send(_:)` and `reload()`.
- **window-title**: The controller's `title` MUST be `<title> — <model name>` once the agent's model resolves to a registry entry, and `<title>` alone before that or when it resolves to none. A window whose content view controller it is shows that title.
- **settings-accessory**: When the view joins a window, the controller MUST add one trailing title-bar accessory holding a ⚙ button (SF Symbol `gearshape`, accessibility label `Agent Settings`) that calls `onOpenSettings`; joining again MUST NOT add a second.

### Config bar

- **config-bar-role**: For a role selector the bar MUST read `Model: <role display name> · <entry name>`, the entry being the first enabled registry entry, in registry order, that holds the role, or `none` when no enabled entry holds it.
- **config-bar-config**: For a config selector the bar MUST read `Model: <entry name>` for an enabled entry, `Model: <entry name> (disabled)` for a disabled one and `Model: Removed model` for one that is gone.
- **config-bar-loading**: Until the agent and the registry are read, and when either read fails, the bar MUST read `Model: —` and `Choose Model…` MUST be disabled.
- **config-bar-load**: The controller MUST read the agent (`agent(_:)`) and the registry (`models()`) when the view appears and after each save.
- **model-name**: The model name in the title MUST be the resolved entry's name; a selector that resolves to no enabled entry has none.

### New Session and Choose Model

- **new-session**: `New Session` MUST create a session for `agentId` titled `Chat` with `createSession(agent:title:)`, close the session shown, and show the new one with an empty transcript; usage starts again from zero. While the request runs, the button MUST be disabled. A failure MUST leave the shown session in place and add an error row with the error's description.
- **host-new-session**: `showNewSession()` MUST close the session shown and show a lazy session with no id (the empty state), creating no session until the first send, exactly as `no-session-on-open`.
- **host-send**: `send(_:)` MUST send the text through the shown session's view model as if typed into the composer; called before any session is shown, it MUST keep the text (the latest call wins) and send it once the first session is shown.
- **host-reload**: `reload()` MUST read the shown session's history again (`LazyAgentChatSession.reload()`, which reads nothing before the first send) and the agent and registry again, for a host whose transport reconnected after envelopes may have been missed.
- **choose-model-popover**: `Choose Model…` MUST open a popover, anchored below the button, holding an `AgentModelChoiceControl` without `Same as Model role`, listing the registry's items and selecting the agent's current selector.
- **choose-model-save**: Choosing an item MUST close the popover, read the agent again, replace only its `model` with the chosen selector, save it with `saveAgent(_:)`, read the registry again, and update the bar and the title. Choosing the selector already saved MUST make no request.
- **choose-model-notice**: After a save, the transcript MUST get the notice `Model changed to <model text>` (the config bar's text without `Model: `), shown only when the transcript already holds messages.
- **choose-model-failure**: A failed save MUST leave the bar unchanged and add an error row with the error's description.

### Session choice

- **opening-session**: On load the controller MUST list the sessions of `agentId` and open the one with the latest `updatedAt` among those of that agent whose title does not start with `Arrival: `.
- **no-session-on-open**: When there is no such session, the controller MUST create none on open; it MUST show the empty state and create a session titled `Chat` on the first send.
- **lazy-first-send**: The first send of a lazy session MUST set the state to responding at once, create the session, subscribe to it, wait for its transcript, and then send the text through it, so the user's message and the turn arrive in order.
- **lazy-create-failure**: When creating the session fails, the lazy session MUST emit an error row carrying `.retry(<the text>)` and return to ready; a later send MUST try to create it again.
- **lazy-ignores-concurrent-send**: A send while the session is being created MUST be ignored.
- **lazy-forward**: Once it has a session, the lazy session MUST forward every event, send, interrupt, close, reload and row update to it.
- **sessions-failure**: When the sessions cannot be listed, the controller MUST behave as if there were none.

### Rows

- **body**: The body MUST be a `ChatView` over an `AIChatViewModel` built on the session, with the host's `emptyState` and the interrupt offered (`isInterruptEnabled`).
- **undo**: Undo on an activity row with an entry id MUST call `undo(entry:caller:)` with the host's `caller`; on success the row MUST become `.undone`.
- **undo-refusal**: A refused Undo MUST set the row `.failed` with `AgentActivityRowModel.refusalText(for:)`: `Already undone`, `Changed since — not undone`, `Can't be undone`, `The notice is gone`, or the error's own description.
- **approve-deny**: Approve and Deny MUST call `approve(_:by:)` / `deny(_:by:)` with `by` = `user` (`ChatApprovalRow.localApprover`, the person at this window) and update the card from the reply.
- **approve-conflict**: A 409 MUST refresh the card from `approval(_:)`; any other failure MUST add an error row with the error's description and leave the card pending.
- **retry**: Retry on an error row MUST send its `.retry` text again.
- **row-actions-once**: A row action already running for a row MUST NOT start a second request for it.

### Status row

- **status-idle**: While not working, the status row MUST read the parts `Session started <time>`, `<n> change(s)`, `<n> waiting for approval` and `<in> in · <out> out`, joined by ` · `, leaving out the start when unknown, each count of zero, and the tokens when both are zero.
- **status-working**: While the session works (its status says so, or the view model is responding), the row MUST read `Working…`, then the tokens, joined by ` · `.
- **status-hidden**: With nothing to say the status row MUST be hidden.
- **status-time**: The start time MUST be the locale's short time (`10:41 AM`).
- **status-tokens**: Token counts MUST be shown as is up to 999, in thousands with at most one decimal from 1 000 (`1k`, `1.2k`, `12.3k`), and in millions from 1 000 000 (`1.3M`), using the locale's decimal separator.
- **status-usage-scope**: The tokens MUST be the session object's sum (since the window opened, or since New Session).

### Side effects

- **no-persistence**: The controller MUST perform no file, database or secure-storage access; every read and write goes through the client.
