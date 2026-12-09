---
id: db77789c-9073-4ef4-b335-3ea0cc6287f8
title: "Chat Window Scripting"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-08
modified: 2026-12-08
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The chat window scripting element, read and write: listing the AI Chat windows, reading each one's state, failure and transcript, setting its provider and model with both checked, making and closing chats, and sending, reading, clearing and interrupting a given chat or the front one."
platforms:
  - swift
  - macos
tags:
  - ai
  - chat
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - 4d0c6859-ed34-46ca-bfe4-ca87234ad684
  - fb5986ef-a077-4f78-9206-135aa27e012f
related:
  - 18c72391-603b-4980-acbe-37634ee684eb
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/AIChatCoordinator.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/Scripting/ScriptableChatWindow.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/Scripting/AIChatCommands.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIChatWindow/Scripting/AIChatCoordinator.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/ChatWindow/AIChatWindowController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/ChatWindow/AIChatViewController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/AIPlugins/Scripting/AIProviderScripting.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Scripting/MainActorScriptCommand.swift (adhsdk)
---

# Chat Window Scripting
## Overview

The `chat window` element of the shared scripting dictionary, with its `chat
message` elements and the chat commands. A chat window is one AI Chat window:
one conversation with one AI provider. A script can list the chat windows,
read each one's state, failure and messages (role and text), set its provider
and model, make and close chats, and send to, read, clear and interrupt a
given chat or the front one. `chat visible`, `show chat`, `hide chat`, `send
message`, `get messages` and `clear messages` keep working, and none of it
brings the app forward.
## Behavioral Requirements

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
## Appearance
Not applicable: a scripting surface, not a visual component.
## States

Not applicable as a visual state. The session states a script reads are
listed under Behavioral Requirements (**state**).
## Accessibility
Not applicable: this surface renders nothing. The windows it drives keep their own accessibility elements.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| chat-window-scripting-001 | make, windows | `make new chat window` | A chat opens behind the front app; the reply is `chat window id …`. |
| chat-window-scripting-002 | provider-checked | Set `provider of chat window 1` to "No Such Provider" | `errAEEventFailed`, naming the providers. |
| chat-window-scripting-003 | model-checked | Set `model of chat window 1` to its own model | Nothing changes. |
| chat-window-scripting-004 | in | `get messages in "no-such-id"` | `-1728`. |
| chat-window-scripting-005 | interrupt | `interrupt chat in chat window 1` with no reply under way | No error; nothing changes. |
| chat-window-scripting-006 | chat-visible | Set `chat visible` to false | Every chat window closes. |
| chat-window-scripting-007 | send-refusals | `send message ""` | `errOSACantAssign`. |
## Edge Cases

- A chat whose view has not loaded (made by `send message` with no window open) reads `connecting` until its session exists.
- A chat window reference held after the window closed answers empty values and no messages; setting its provider or model is refused.
- A model set on a chat window is stored against its provider, so every chat on that provider uses it next, as the window's chooser already does.
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `toolSource` | chat tool source | none | The host's tools every chat may call; scripting does not change it. |
## Deep Linking
Not applicable: no URL reaches this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates it; every build and channel answers.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy

A script reads the transcripts the user can see in the chat windows and sends
messages to the provider the chat already talks to, with the user's own
configuration. It reads no secret and changes no provider's credentials.
## Logging

| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes

- **AppKit**: Cocoa Scripting, through the shared scripting router's element
  collection. Chat windows are `NSObject` wrappers holding the window
  controller weakly; messages are snapshots whose specifier is a unique-id
  specifier on their chat window's (`containedElementSpecifier`). The
  commands decode `in` as the File Browser commands do.
## Design Decisions

- **The model is stored, the provider is not.** The chat session reads the
  provider's stored model on every turn, so a model a script sets must be
  stored to be used, as the window's chooser does; the provider pop-up
  never stored a default, so a scripted provider does not either.
- **`chat visible` false closes rather than hides**, as `hide chat` does: an
  ordered-out chat keeps its session and nothing can reach it again.
## Compliance

Separation of concerns passes: the chat coordinator owns the element, the
window controller owns the chat's selection, and the provider checks are the
AI provider surface's. Error handling passes: every refusal is a script error
with a number and a sentence. Unit-test coverage is pending the Test phase.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-08 | Mike Fullerton | First version (applescript-read-write phase 5): chat windows and their messages read and write, interrupt chat, `in` on the chat commands. |
