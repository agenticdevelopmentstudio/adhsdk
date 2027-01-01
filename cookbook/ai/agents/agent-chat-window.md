---
id: 05d645fd-9767-4689-ad96-f27ae8cdafe4
title: "Agent Chat Window"
type: ingredient
version: 1.1.1
status: draft
language: en
created: 2026-12-06
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "An AppKit view controller for chatting with one agent: a config bar with the model, New Session and Choose Model…, a settings button, the chat transcript with Undo, Approve, Deny and Retry, and a status row with changes, approvals and tokens."
platforms:
  - swift
  - macos
tags:
  - ai
  - agents
  - chat
  - ui-component
depends-on:
  - 2d091eee-b20e-458f-b889-ed958406a9cc
  - ae9812d2-a470-4d68-ae54-752277dbc05f
  - 4d0c6859-ed34-46ca-bfe4-ca87234ad684
related:
  - 8306b958-44f1-45b9-858d-757bd1d4ed32
  - f9f7ae23-0da9-41fb-a065-968a028d059e
references: []
approved-by: ""
approved-date: ""
---
# Agent Chat Window
## Overview
The Agent Chat Window is the content of a chat window that talks to one agent of an agent host: the existing chat transcript and composer, with a bar above them that names the agent's model and offers New Session and Choose Model…, a ⚙ title-bar button that opens the host's agent settings, and a status row that says when the session started, how many changes the agent made, how many approvals wait, whether it is working, and the tokens used.

It is an `NSViewController`, `AgentChatViewController`, created with `init(client: AgentClient, agentId: String, title: String, emptyState: ChatEmptyState, caller: String, onOpenSettings: () -> Void)`. Everything it shows and does goes through the client: it reads the agent and the model registry, picks the session to open, builds a [Chat View](cookbook:4d0c6859-ed34-46ca-bfe4-ca87234ad684) over an [Agent Chat Session](cookbook:ae9812d2-a470-4d68-ae54-752277dbc05f), and runs Undo, Approve, Deny and Retry for the transcript's rows. A host supplies only the client, the agent id, its window title, its empty-state text and suggestions, its caller label and what ⚙ opens.

The session it opens is the agent's newest session that an arrival turn did not open, so a command-line chat and the window continue one conversation. When there is none, nothing is created on open: the first send creates a session titled `Chat` (`LazyAgentChatSession`). The status-row text and the bar's model text are pure functions (`AgentChatStatusText`, `AgentChatModelText`), tested without a window.

The routes are [Agent Handlers](cookbook:f9f7ae23-0da9-41fb-a065-968a028d059e) through [Agent Client](cookbook:2d091eee-b20e-458f-b889-ed958406a9cc); Undo's refusal texts are those of [Agent Activity View](cookbook:8306b958-44f1-45b9-858d-757bd1d4ed32). The source is Swift/AppKit in `AgenticDeveloperHubSDK`: `macOS/Features/AgentChat/` (`AgentChatViewController.swift`, `AgentChatViewController+Actions.swift`, `AgentChatConfigBarView.swift`, `AgentChatStatusText.swift`) and the headless `Agents/Client/LazyAgentChatSession.swift`. The tests are `Tests/AgenticDeveloperHubSDKMacOSTests/AgentChat/AgentChatStatusTextTests.swift` and `Tests/AgenticDeveloperHubSDKAgentsTests/Client/LazyAgentChatSessionTests.swift`, each named by its vector number.
## Behavioral Requirements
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
## Appearance
- **Layout**: top to bottom, the config bar, a hairline, then the chat view filling the rest (its transcript, status row and composer).
- **Config bar**: 8pt top and bottom, 16pt leading and trailing; `Model:` in the theme's secondary text color, the model text in the primary color, both in the caption font; a flexible space; then `New Session` and `Choose Model…` as small bordered buttons 8pt apart.
- **Title bar**: the window title as the system draws it; the ⚙ button trailing, borderless, in the secondary color.
- **Popover**: 12pt padding around the `AgentModelChoiceControl`, at least 240pt wide; transient (closes on a click outside).
- **Status row**: the chat view's own; a small spinner precedes it while working.
- **Motion**: none of its own; the popover uses the system's animation.
## States
| State | Appearance change |
|-------|------------------|
| Loading | The bar reads `Model: —`, `Choose Model…` is disabled; the transcript shows the session's history once loaded |
| Empty | No session yet, or a session with no messages: the empty state with its suggestion chips |
| Conversation | The transcript; the status row reads `Session started …` with the counts and tokens |
| Streaming | The status row reads `Working…` and the tokens; the composer's stop button shows |
| Failed turn | An error row with Retry |
| Creating session | After the first send: the composer is disabled until the session answers; during New Session the button is disabled |
| Saving model | The popover closes; the bar updates when the save is read back |
| Unavailable | The agent cannot be read: `Model: —`; a send reports the host's error as an error row |
## Accessibility
- **Labels**: the ⚙ button is labeled `Agent Settings`; `New Session` and `Choose Model…` are labeled by their titles; the bar's model text is a static text whose value is the whole `Model: …` line.
- **Status row**: exposed as static text; a change of it is not announced (it changes with every usage event).
- **Keyboard path**: Tab reaches `New Session`, `Choose Model…`, then the chat view's own path; in the popover the popup takes focus and Escape closes it.
- **Identifiers**: `agent-chat.model`, `agent-chat.new-session`, `agent-chat.choose-model`, `agent-chat.settings`.
- **Rows**: the activity, approval and error rows are the chat view's and carry their own labels.
## Conformance Test Vectors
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
## Edge Cases
- **Agent missing** (404 for `agentId`): the bar reads `Model: —` and `Choose Model…` stays disabled; the transcript still works, and a send reports the host's error. Level: MUST.
- **No agent host** (every agent route answers 404): as above; the transcript's history read fails into its own error row. Level: MUST.
- **Role outside the catalog**: shown by its raw id through `ModelRole.displayName(for:)`. Level: MUST.
- **New Session during a turn**: the old session is closed, not interrupted; its turn finishes on the host. Level: MUST.
- **Undo of a row with no entry id** (a row still running): no request. Level: MUST.
- **Approval resolved elsewhere first**: Approve answers 409 and the card is refreshed to show who answered. Level: MUST.
- **Window closed**: the controller closes its session when it is released, ending the streams. Level: MUST.
## Configuration
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `client` | `AgentClient` | none, required | Every read, write and live stream |
| `agentId` | `String` | none, required | The agent whose model and sessions are shown |
| `title` | `String` | none, required | The window title before ` — <model name>` |
| `emptyState` | `ChatEmptyState` | none, required | What an empty transcript says, and its suggestions |
| `caller` | `String` | `Agent Chat` | The caller label sent with Undo |
| `onOpenSettings` | `() -> Void` | none, required | What the ⚙ button opens |
## Deep Linking
Not applicable: the controller handles no URL scheme, route or deep link; a host opens the window itself.
## Localization
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `agent.chat.model` | `Model: %@` | Config bar |
| `agent.chat.model.label` | `Model:` | Config bar label |
| `agent.chat.model.unknown` | `—` | Config bar before the agent is read |
| `agent.chat.model.role` | `%1$@ · %2$@` | Config bar: role display name, then the entry |
| `agent.chat.new-session` | `New Session` | Button |
| `agent.chat.choose-model` | `Choose Model…` | Button |
| `agent.chat.settings` | `Agent Settings` | ⚙ button's label and tooltip |
| `agent.chat.title` | `%1$@ — %2$@` | Window title |
| `agent.chat.session-title` | `Chat` | Title of a session the window creates |
| `agent.chat.status.started` | `Session started %@` | Status row |
| `agent.chat.status.change` / `agent.chat.status.changes` | `%d change` / `%d changes` | Status row |
| `agent.chat.status.waiting` | `%d waiting for approval` | Status row |
| `agent.chat.status.working` | `Working…` | Status row |
| `agent.chat.status.tokens` | `%1$@ in · %2$@ out` | Status row |

`none`, `Removed model` and `<name> (disabled)` are `AgentModelChoiceStrings`'; the refusal texts are `AgentActivityText`'s; `Model changed to %@` is `AIChatViewModel`'s. Model names, summaries and reasons are data and are not translated.
## Accessibility Options
| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: nothing of its own animates. |
| Increase Contrast | Colors come from the theme palette, which handles it. |
| Differentiate Without Color | Supported: every state is text. |
| Reduce Transparency | Not applicable: the view is opaque. |
## Feature Flags
Not applicable: the controller has no feature-flag checks.
## Analytics
Not applicable: the controller records no events.
## Privacy
The window shows the user's conversation with the agent, the agent's changes to their notices, and the model registry's entry names (never a secret: no route answers one). It keeps them in memory only and writes none to disk or a log. Undo carries the entry id and the caller label; Approve and Deny carry the request id and `user`.
## Logging
Not applicable: the controller performs no logging.
## Platform Notes
- **AppKit**: the source. An `NSViewController` whose view stacks `AgentChatConfigBarView` over a `ChatView`; the ⚙ button is an `NSTitlebarAccessoryViewController`; Choose Model… is an `NSPopover`. The texts are the AppKit-free `AgentChatStatusText` and `AgentChatModelText`, and the lazy session is the headless `LazyAgentChatSession` in `AgenticDeveloperHubSDKAgents`.
- **SwiftUI**: a view with a toolbar item for ⚙, an `HStack` bar and a `.popover`, over the same session and texts.
- **UIKit**: a navigation bar item for ⚙ and a `UIMenu` for Choose Model…, over the same session.
- **Compose**: a `TopAppBar` with the gear action, a `Row` bar and a `DropdownMenu`, over a `Flow<ChatEvent>` session.
- **React/Web**: a header with a gear button and a popover menu, over the same client and event stream.
- **WinUI 3**: a `CommandBar` with the gear and a `MenuFlyout`, over the same session.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentChat/AgentChatViewController.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentChat/AgentChatViewController+Actions.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentChat/AgentChatConfigBarView.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/AgentChat/AgentChatStatusText.swift` | unverified |
| apple | `packages/apple/AgenticDeveloperHubSDK/Agents/Client/LazyAgentChatSession.swift` | unverified |

## Design Decisions
**Decision**: No session is created when the window opens; the first send creates it (`LazyAgentChatSession`).
**Rationale**: Opening the window to look must not leave an empty session behind, and a lazy session lets the chat view be built once, before any session exists, instead of being rebuilt on the first send.
**Approved**: pending

**Decision**: The lazy session sends the first text only after the new session's transcript has loaded.
**Rationale**: A send before the load would be overwritten by the load's `transcriptLoaded`; waiting costs one local round trip and keeps the user's message and the turn in order.
**Approved**: pending

**Decision**: Approve and Deny send `by: "user"` (`ChatApprovalRow.localApprover`), while Undo sends the host's caller label.
**Rationale**: The person at the chat window is the user, and `user` is the name the approval card and the activity view both read as `you` (mockups 3 and 4: `Approved by you`, `approved by you`); the caller label there would read `Approved by Rooster app`, against the mockups. Undo's caller is recorded as the entry's actor label, where it tells the clients apart.
**Approved**: pending

**Decision**: The status row is one line, the counts and the tokens joined by ` · `.
**Rationale**: `ChatView.setStatus` takes one text; the mockup's two spans read the same joined, and the pure helper keeps the wording testable.
**Approved**: pending

**Decision**: A role is resolved locally, from the registry list, as `AgentModelChoice` does.
**Rationale**: The bar, the title and the popup then always agree, and one read of the registry serves all three instead of a `resolve` call per role.
**Approved**: pending

**Decision**: Choose Model… shows `AgentModelChoiceControl` in a popover rather than a menu of its own.
**Rationale**: The settings panel and the chat window then list the same items through the same control, so the two never disagree on what a role resolves to.
**Approved**: pending
## Compliance
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

The texts, the session choice and the lazy session are tested; the controller's wiring of the rows to the client has no test of its own, so coverage is partial. Screen-reader support is partial: the controls carry labels and identifiers, but VoiceOver has not been checked on screen. Every string the controller draws goes through `NSLocalizedString`.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-12-07 | Claude Opus 5.5 | host-reload: reload() for a host whose transport reconnected (Rooster wires it to the XPC/HTTP reconnect) |
| 1.0.2 | 2026-12-06 | Mike Fullerton | Host calls showNewSession() and send(_:) (requirements host-new-session, host-send), for a host's deep links |
| 1.0.1 | 2026-12-06 | Claude Opus 5.5 | Implemented: `macOS/Features/AgentChat/` and `Agents/Client/LazyAgentChatSession.swift`; vectors 001–010 in AgentChatStatusTextTests, 011–017 in LazyAgentChatSessionTests |
| 1.0.0 | 2026-12-06 | Claude Opus 5.5 | Initial creation from the Phase 4 design (section 4.3) and mockup 3; code planned, not yet written |
