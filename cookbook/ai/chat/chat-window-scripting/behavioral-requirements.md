
The names below (`chat window`, `chatWindows`, `chat message`,
`chatMessages`, `state`, `failure`, `provider`, `model`, `role`, `text`,
`interrupt chat`, `in`) are the AppleScript dictionary vocabulary this surface
implements, its external interface.

- **owner**: the `chat window` element and the chat commands MUST be registered by the app's AI chat coordinator.
- **windows**: the application's chat windows MUST be its open AI Chat windows, oldest first, each found by an id of its own that no later chat reuses.
- **state**: `state` MUST be `connecting`, `ready`, `responding`, `failed` or `closed` from the chat session, and `unconfigured` when the chat has no provider; `failure` MUST be the failure's message when the state is `failed` and empty otherwise.
- **messages**: a chat window's messages MUST be its transcript, oldest first, each with its id, its `role` spelled as `get messages` spells it, and its `text`.
- **provider-checked**: setting `provider` MUST point the chat at the AI provider of that name (exact, then ignoring case), starting a fresh transcript when it differs and changing nothing when it is the same; an unknown name MUST be refused with `errAEEventFailed` naming the providers; it MUST NOT change any stored default.
- **model-checked**: setting `model` MUST check the model against the chat's provider as the AI provider surface does and store it against that provider, as the window's Model chooser does, so the next turn goes to it; the same model MUST change nothing.
- **make**: `make new chat window` MUST open a chat without making the app active, applying an optional `provider` and `model`; a refused provider MUST open nothing, and a refused model MUST close the chat it opened.
- **delete-closes**: `delete` or `close` of a chat window MUST close it.
- **in**: `send message`, `get messages`, `clear messages` and `interrupt chat` MUST act on the chat window `in` names (a chat window or its id), else on the front chat (the key one, else the newest); an `in` that names no open chat MUST fail with `-1728`.
- **send-refusals**: `send message` MUST refuse empty text, a named chat with no provider and, with no `in`, an app with no provider configured, each with `errOSACantAssign` and a sentence.
- **interrupt**: `interrupt chat` MUST stop the reply under way, as the Stop button does, and do nothing when none is.
- **chat-visible**: setting `chat visible` to true MUST show the front chat or open one, and to false MUST close every chat window.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward or make it active.
- **main-actor**: every read, write and command MUST run on the main actor.
