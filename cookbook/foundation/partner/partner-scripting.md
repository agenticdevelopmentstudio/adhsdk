---
id: a02f2d97-70b9-4447-afdf-61b684fe48a2
title: "Partner Scripting"
type: ingredient
version: 1.0.0
status: review
language: en
created: 2026-12-09
modified: 2026-12-09
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "The Coding Partner's scripting surface, read and write: the application's partner (enabled, state, queued count; show, restart, new session, clear transcript, purge done), its attention items with their buttons as commands, its code reviews with show review, and its jobs (make, delete, set, run job); its permission settings are named only to be refused."
platforms:
  - swift
  - macos
tags:
  - partner
  - scripting
  - cocoa-scripting
  - applescript
depends-on:
  - d5812249-f235-43df-9cd7-504220da1a7d
  - d6ff4cf9-05b9-43f0-96d2-b4c8454dd6d1
  - 2a298bb0-d8af-40aa-8fec-42dd3b1d8f43
  - 79810488-c613-4f9b-af2a-4ba9d8ee1c26
  - 29db699c-56f4-40da-a8f7-b96a0cf820b0
related:
  - 3bf96b84-7a8c-49ae-a8f7-32d0e53a5a49
  - db77789c-9073-4ef4-b335-3ea0cc6287f8
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Partner/PartnerCoordinator.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Partner/PartnerController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Partner/Window/PartnerSplitViewController.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Partner/Scripting/ScriptablePartner.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Partner/Scripting/PartnerScriptCommands.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Features/Partner/Scripting/PartnerCoordinator.sdef-fragment (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Scripting/MainActorScriptCommand.swift (adhsdk)
---

# Partner Scripting
## Overview
The Coding Partner's part of the shared scripting dictionary. A script reads
the application's `partner` (whether it is `enabled`, its `state` and its
`queued count`), sets `enabled` to start or stop it, and sends it `show
partner`, `restart partner`, `new partner session`, `clear partner transcript`
and `purge done`. It reads the partner's `attention item`s and presses their
buttons with `begin discussion`, `resolve` and `confirm`, or follows them with
`show session` and `open reference`; reads its `code review`s and shows one
with `show review`; and makes, changes, deletes and runs its `job`s. What the
partner may do unasked (its permission mode and allowed tools) is named in the
dictionary only so a script that asks is refused by name. None of it brings
the app forward, and nothing a script does starts claude except what the
toolbar's own Start and Restart would.
## Behavioral Requirements
The names below (`partner`, `coding partner`, `attention item`, `code review`, `job`,
`codingPartner`, `partnerAttentionItems`, `partnerReviews`, `partnerJobs`,
`enabled`, `state`, `queued count`, `permission mode`, `allowed tools`, `kind`,
`text`, `reference`, `created by`, `creation date`, `modification date`,
`completion date`, `button`, `project name`, `project path`, `sha`, `branch`,
`subject`, `author name`, `commit date`, `summary`, `skip reason`, `start
date`, `finish date`, `session id`, `name`, `schedule`, `guidelines`, `built
in`, `step count`, `show partner`, `restart partner`, `new partner session`,
`clear partner transcript`, `purge done`, `begin discussion`, `resolve`,
`confirm`, `show session`, `open reference`, `show review`, `run job`) are the
AppleScript dictionary vocabulary this surface implements, its external
interface.

- **one-feature**: every element, property and command MUST come from the Coding Partner feature and its one sdef fragment, so an app composes all of it or none of it.
- **partner-enabled**: setting `enabled` MUST write the same setting Settings > Coding Partner > Enabled writes, so the partner starts or stops exactly as it does from Settings.
- **partner-state**: `state` MUST be the toolbar's state text; `queued count` the number of turns waiting.
- **permissions-refused**: reading or setting `permission mode` or `allowed tools` MUST fail with the scripting error `unsupported`, naming the property; nothing MUST change.
- **restart**: `restart partner` MUST run the toolbar's Restart (stop, apply guidelines, start) and answer the state after it; `new partner session` MUST forget the partner's session id first, as New Conversation does without its sheet.
- **clear-transcript**: `clear partner transcript` MUST empty the stored transcript and the chat showing it, and MUST keep the partner's session.
- **purge-done**: `purge done` MUST delete every done attention item and answer how many went; open items MUST stay.
- **attention-enumeration**: the application's attention items MUST be every item in the store, done ones included, read only.
- **attention-buttons**: `begin discussion`, `resolve` and `confirm` MUST run the card's own button through the window, with the controller's refusals (unknown item, wrong button, already answered) as script errors; `button` MUST name what the card shows.
- **discuss**: `begin discussion` MUST show the window with the quoted item in the composer and answer the quoted text.
- **reference**: `show session` MUST refuse an item naming no session; `open reference` MUST refuse an item with no reference.
- **reviews**: the application's code reviews MUST be every review in the store, read only; `show review` MUST show the window on the session that ran it.
- **jobs**: `make new job with properties {name:N}` MUST add a job of the script's own, and run it once at once when it is enabled with no schedule; `delete` MUST remove it; a built-in job MUST refuse `delete` and a new `name`.
- **schedule**: `schedule` MUST be 0 (run only when asked) or at least 60 seconds; anything else MUST fail and change nothing.
- **run-job**: `run job` MUST queue one run of an enabled job and answer the queued count; a disabled job MUST be refused.
- **never-foreground**: no read, write or command of this surface MUST bring the app forward.
- **main-actor**: every read, write and command MUST run on the main actor.
## Appearance
Not applicable: a scripting surface, not a visual component.
## States
Not applicable: a scripting surface; the states it reports are the partner's own (stopped, starting, idle, thinking, failed) and its items', reviews' and jobs'.
## Accessibility
Not applicable: this surface renders nothing. The Coding Partner window it drives keeps its own accessibility elements (`partner.attention.<id>.<button>`, `settings.partner.*`).
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| partner-scripting-001 | permissions-refused | `get permission mode of partner` | Error `unsupported`, naming the permission mode. |
| partner-scripting-002 | partner-enabled | `set enabled of partner to true` under a test home | The setting is on; `state` reads `Failed: …` (no automation endpoint), and no claude process starts. |
| partner-scripting-003 | jobs, schedule | `make new job with properties {name:"j", schedule:30}` | Fails; no job is added. |
| partner-scripting-004 | jobs | `delete` a built-in job | Error `unsupported`; the job remains. |
| partner-scripting-005 | purge-done | `purge done` with two done items and one open | Answers 2; the open item remains. |
| partner-scripting-006 | attention-buttons | `resolve` a notification | Fails: its button is confirm. |
| partner-scripting-007 | run-job | `run job` a disabled job | Fails naming that it is disabled. |
## Edge Cases
- An item, review or job gone between a script reading it and acting on it answers `-1728`.
- `restart partner` with the partner disabled answers `Stopped`.
- `new partner session` while a turn runs stops it first, as Restart does.
- A job made disabled is saved and not run.
## Configuration
Not applicable: the surface reads the feature's controller, store and settings, which tests build over a scratch store.
## Deep Linking
Not applicable: no URL opens the partner through this surface.
## Localization
Not applicable: the error strings are script errors, read by a script's author, not the app's user interface.
## Accessibility Options
Not applicable: this surface renders nothing.
## Feature Flags
Not applicable: no flag gates the surface; the partner itself is off until enabled.
## Analytics
Not applicable: this surface makes no analytics call.
## Privacy
A script reads what the partner window shows: its attention items, the
reviews of landed commits and the jobs' guidelines. This surface makes no
network transmission of its own; a restart starts claude only as the toolbar
does.
## Logging
| Event | Level | Message |
|-------|-------|---------|
| (none) | — | This surface emits no log messages; its failures are script errors. |
## Platform Notes
- **AppKit**: Cocoa Scripting. The `partner` is an application property
  (`codingPartner`, in the feature's scripting keys); its `enabled` is set
  through key-value coding on the wrapper. Attention items, code reviews and
  jobs are element collections on the shared scripting router, each wrapper's
  `objectSpecifier` a unique-id specifier on the application. Restart and new
  session suspend their Apple Event until the controller has started again.
## Design Decisions
- **"code review", not "review".** One name has one code across the
  dictionary, and `review` is already a commit's property (WgRv).
- **The class is "coding partner", the property `partner`.** A class and a
  property of one name make `enabled of partner` compile against the class,
  which has no such property, so the class takes the longer name.
- **Permissions are refused by name.** The permission mode and allowed tools
  decide what the partner does without asking; they stay in Settings, where a
  person sets them, and a script that asks gets `unsupported` naming them
  rather than a silent "no such property".
- **Buttons go through the window.** The commands call the split view the
  card buttons call, so a discussion begun by a script is the one the composer
  replies to.
- **`run job`** is the one command beyond the window's buttons: a job of the
  script's own with no schedule otherwise runs only when made.
## Compliance

Separation of concerns passes: the feature owns the elements and commands,
and the controller and window own the actions. Error handling passes: every
refusal is a script error with a number and a sentence. Unit-test coverage is
pending the Test phase.
## Change History
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-12-09 | Mike Fullerton | First version (applescript-read-write phase 8): the partner, attention items, code reviews and jobs. |
