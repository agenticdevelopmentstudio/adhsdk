---
id: d5812249-f235-43df-9cd7-504220da1a7d
title: "Scripting Support"
type: ingredient
version: 1.4.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Three primitives that add AppleScript execution and Cocoa Scripting command support to a macOS app — a script runner that returns a structured result, a command base that serializes command handling onto one execution context, and a helper that builds a scripting locator for an application-level element."
platforms:
  - swift
  - macos
tags:
  - scripting
  - applescript
  - cocoa-scripting
depends-on:
  - 00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19
  - 00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377
related: []
references:
  - packages/apple/AgenticDeveloperHubSDK/macOS/Scripting/AppleScriptRunner.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/Scripting/MainActorScriptCommand.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/macOS/SystemIntegration/ScriptingReExports.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKMacOSTests/Scripting/AppleScriptRunnerTests.swift (adhsdk)
  - packages/apple/AgenticDeveloperHubSDK/Tests/AgenticDeveloperHubSDKMacOSTests/Scripting/MainActorScriptCommandTests.swift (adhsdk)
approved-by: ""
approved-date: ""
---

# Scripting Support

## Overview

Three small, independent primitives that give an app AppleScript and
scripting-dictionary support without each app-shell reimplementing the same
cross-context bridging boilerplate. A script-running operation compiles and
executes an AppleScript source string and returns a structured result instead
of an unrepresentable failure. A command base is what a scriptable command
handler inherits from so its command-handling override runs on a single,
serialized execution context without each handler re-deriving that bridge by
hand. An element-locator helper builds the scripting locator a scriptable
wrapper returns for an element that hangs directly off the application (a
pane, tab, project window, or terminal session). All three live in one
scripting module and are re-exported through the toolkit's feature layer so
existing call sites keep working. The script-running operation depends only
on the platform's foundational, UI-free layer; the command base and the
element-locator helper additionally depend on the platform's UI framework.

Above those primitives sits the machinery that makes a feature scriptable
once, for every app that composes it, with no scripting code in any app
target. A feature's dictionary fragment, its scriptable classes, its commands
and its element registrations live in the toolkit beside the feature; an app
gets a feature's scripting by composing the feature.

- **A composed dictionary.** Each feature ships one dictionary fragment
  (`<Feature>.sdef-fragment`, root `<fragment feature="<AppFeature subclass>">`)
  in its own scripting folder; a fragment with no `feature` attribute is a base
  fragment and goes into every app (the Standard Suite, the app commands and
  the window commands). A discovery step finds every feature subclass in the
  toolkit and every one an app's composition sources construct, so an app's
  dictionary is the base fragments plus the fragment of each feature it
  constructs, and nothing lists an app's features a second time. A composer
  merges the fragments deterministically (suites by code, application
  class-extensions into one, sorted output) and refuses clashes; a build-phase
  template writes the result into the bundle before signing.
- **Application-level routing.** A scripting application delegate is the base
  class of every app's delegate and owns the app's scripting router: a key on
  the application object, and the scripting key-value entry points for lookup
  by unique ID or name and for insert and remove, reach the router, and an
  unknown key gets the scripting bridge's ordinary unknown-key error. An app's
  whole scripting code is registering its features with the router once.
- **An element registry.** A feature registers each element collection it
  serves on the application object; the router then serves the collection,
  lookup by unique ID and by name, and make, delete, duplicate, move and
  property set, refusing what the model does not support with an
  operation-not-supported error that names the class.
- **Standard Suite commands** (make, delete, duplicate, move) that resolve to
  the registered collections and fall back to the scripting bridge's own
  commands for anything no collection claims.
- **A coverage check** that reports, per app, the features it composes, the
  features missing a fragment or a registration, and any app-target file that
  carries scripting code, and fails while anything is missing.
- **An accessibility audit** that walks a running app's windows, menu bar and
  status-item menu by process id and reports interactive elements missing a
  role, label, identifier, readable value or action, and identifiers repeated
  within a window, under the identifier rule `<feature>.<element>[.<id>]`;
  menu items get identifiers from their menu path.

## Behavioral Requirements

- **script-compilation-and-execution**: The script-running operation MUST compile the given AppleScript source string and, when compilation succeeds, MUST execute it.
- **compile-failure-result**: The script-running operation MUST return a compile-failed result when compiling the given source string fails.
- **runtime-failure-result**: The script-running operation MUST return a runtime-failed result carrying a message and a number when execution produces a non-empty error description, with the message taken from that description's error-message entry and the number from its error-number entry.
- **runtime-failure-fallback-values**: The script-running operation MUST substitute the literal string "unknown error" for the message when the error description has no string value for its error-message entry, and MUST substitute `0` for the number when the description has no integer value for its error-number entry.
- **success-result-value**: The script-running operation MUST return a success result carrying the executed script's own textual result value when the error description is empty.
- **success-value-nilable**: Callers MUST treat the textual value a success result carries as possibly absent, since the executed script's own result is not guaranteed to produce a textual value for every script.
- **result-value-equality**: The result type MUST support equality comparison, comparing the success, compile-failed, and runtime-failed cases (and their carried values) by value.
- **runner-caller-thread**: The script-running operation MUST execute synchronously on the thread it is called from and MUST NOT dispatch the compile-or-execute work to any other thread or queue internally.
- **caller-main-thread-marshaling**: Callers SHOULD invoke the script-running operation on the platform's main thread on system versions where the underlying scripting engine requires it, per the documented guidance that the engine requires the main thread on some system versions and that a caller running on a background execution context should marshal to the main thread if needed.
- **command-default-behavior**: The command base's default command-handling behavior, when a subclass does not override it, MUST return an absent value.
- **command-runs-on-serialized-context**: A subclass's command-handling override MUST run on the base's single serialized execution context, since the override point itself is isolated to that context.
- **command-default-implementation-bridges-context**: The command base's default-implementation operation MUST invoke the command-handling override from inside a bridge onto that same serialized execution context.
- **command-result-propagation**: The command base's default-implementation operation MUST return exactly the value produced by that invocation of the command-handling override, with no transformation.
- **command-return-type-freedom**: A subclass's command-handling override MAY return any value assignable to the command base's declared open result type, including an absent value, since the default-implementation operation's own contract returns that same open result type.
- **element-specifier-result**: The element-locator helper MUST return a locator built from the application's own scripting class description as the container class description, the given key, and the result of calling the given unique-id closure, when the application's own class description resolves to a scripting class description.
- **element-specifier-nil-fallback**: The element-locator helper MUST return an absent value when the application's own class description does not resolve to a scripting class description.
- **element-specifier-runs-on-serialized-context**: The element-locator helper MUST perform the application's-class-description read, the unique-id call, and the locator construction from inside a bridge onto the platform's serialized main execution context.
- **element-specifier-no-container-specifier**: The element-locator helper MUST pass an absent container locator, since every element it addresses hangs directly off the application.
- **screenshot-respects-capture-exclusion**: `screenshot window` MUST refuse, with `NSOperationNotSupportedForKeyScriptError` and no file, a window whose `sharingType` is `.none`, so a window that keeps itself out of screen capture (the Secrets window, a revealed private terminal) is never photographed for a script.
- **fragment-per-feature**: Each scriptable feature MUST declare its dictionary terms in exactly one fragment file beside the feature's code, whose root element names the feature subclass that owns it; a fragment with no feature attribute MUST be treated as a base fragment.
- **composed-dictionary-membership**: An app's composed dictionary MUST contain every base fragment plus the fragment of each feature the app's composition sources construct, and MUST NOT contain the fragment of a feature the app does not construct.
- **feature-discovery-from-composition**: The discovery step MUST derive an app's feature list from the app's composition sources (the feature subclasses they construct) and MUST NOT read a second, hand-written list of the app's features.
- **compose-merge-rules**: The composer MUST merge suites that share a four-character code into one suite (one name per code) and MUST merge every `application` class-extension into one.
- **compose-deterministic**: The composer MUST produce byte-identical output when given the same fragments, whatever order they are given in.
- **compose-refuses-clashes**: The composer MUST fail, naming both places, when a class or command is defined twice, or when a term's name and four-character code disagree with another use of either.
- **compose-refuses-bad-fragment**: The composer MUST fail, naming the file, on a missing or malformed fragment, and MUST write no output when it fails.
- **compose-validates-output**: The composer SHOULD validate its output with the platform's scripting-definition checker when that checker is installed.
- **composed-dictionary-in-bundle**: The build MUST write the composed dictionary into the app bundle's resources before the bundle is signed, and the app's information property list MUST enable AppleScript and name that dictionary.
- **dictionary-compatibility**: A composed dictionary MUST keep the name and code of every class, property, element and command an earlier shipped dictionary declared, and the suite's name and code MUST be the same in every app, so one script runs against any app that composes the feature.
- **scripting-delegate-base**: Every app's application delegate MUST inherit from the scripting application delegate, which owns the app's scripting router.
- **delegate-routes-keys**: The scripting application delegate MUST claim, read and write every key its router handles, and MUST route the scripting key-value entry points (lookup by unique ID, lookup by name, insert, insert at index, remove at index) to the router's element registry.
- **unknown-key-default-error**: A key the router does not handle MUST fall through to the platform's default undefined-key behaviour, which a script sees as an unknown-key error, and MUST NOT crash the app.
- **feature-registers-elements**: A feature MUST register each element collection it serves on the application object from its scripting-registration hook, giving the collection's key, its class name, the element source, and the make, delete, duplicate, move and property declarations it supports.
- **registry-serves-collection**: The router MUST serve a registered collection's elements for its key with no collection-specific accessor written by the feature or the app.
- **registry-unique-id-lookup**: The router MUST resolve a unique-ID specifier on a registered key to the element whose unique ID equals the given value, accepting any specifier value type, and MUST answer no match when the value's type differs from the elements' unique-ID type.
- **registry-name-lookup**: The router MUST resolve a name specifier on a registered key to the first element, in the collection's order, whose name equals the given value.
- **registry-make**: The router MUST create an element through the collection's make operation with the given properties, and MUST refuse, before anything is made, a property the collection does not declare or declares read-only.
- **registry-delete-duplicate-move**: The router MUST delete, duplicate or move an element through the collection's matching operation when the collection supplies it.
- **registry-set-property**: The router MUST set a declared read-write property to a value of its declared type, and MUST refuse a read-only property or a value of the wrong type.
- **registry-refusal-error**: Every operation the collection does not support MUST be refused with the operation-not-supported-for-key scripting error and a message naming the class, and MUST NOT be silently ignored.
- **standard-suite-commands**: The make, delete, duplicate and move commands MUST resolve the class or the receivers, find the registered collection and call it, and MUST fall back to the scripting bridge's own create, delete, clone and move commands for anything no collection claims.
- **window-visible-property**: A registered window that declares a visible key MUST get a read-write application property under that key, with no accessor written by the feature or the app: reading it answers whether the window is on screen, setting it true shows the window and setting it false hides it.
- **window-show-hide-commands**: A window's show and hide commands MUST show and hide it through the same operations as its visible property, so the two never disagree, and MUST report an error naming the window when no feature registered it, never a quiet success.
- **window-show-never-activates**: Showing a window by script, through its property or its show command, MUST NOT activate the app or take the keyboard from another app.
- **coverage-report**: The coverage check MUST print, per app, the features it composes, the features missing a fragment, the features that register no scripting (each missing feature named once with all of its gaps), and the app-target files that carry scripting code, and MUST exit non-zero while anything is missing.
- **ax-identifier-rule**: Every accessibility identifier MUST follow `<feature>.<element>[.<id>]` and MUST NOT be renamed once shipped.
- **ax-menu-identifiers**: Every item of the main menu and the status-item menu MUST carry an identifier derived from its menu path (`menu.<top>.<item>`, kebab-case English titles), including items the platform adds to a menu after it is built.
- **ax-audit-findings**: The accessibility audit MUST walk every window of a running app by process id, with the menu bar and the status-item menu, and MUST report each interactive element with no role, no label, no identifier, no readable value or no action, and each identifier repeated within one window.
- **ax-audit-by-pid**: The accessibility audit MUST address the app by process id and MUST NOT resolve it by name or bring it to the foreground.
- **ax-audit-secure-value**: The accessibility audit MUST NOT read or print the value of a secure text field.
- **ax-audit-system-items**: The accessibility audit MUST leave out the system's own menu and the window server's own items, which belong to the system, not the app.
## Appearance

Not applicable — this is a scripting-bridge utility, not a visual component.

## States

Not applicable — this is a scripting-bridge utility, not a visual component.

## Accessibility

The scripting primitives draw nothing, but the same contract makes every app
drivable through the accessibility API, and this recipe owns its rules:

- **Identifiers** follow `<feature>.<element>[.<id>]`, the optional `<id>`
  telling apart repeated elements (one per row or per pane), are unique within
  a window, and are never renamed once shipped, because scripts and UI tests
  address them.
- **Menus.** The menu-accessibility helper gives every item of the main menu
  and the status-item menu an identifier from its path (`menu.<top>.<item>`,
  kebab-case English titles, so the identifier does not change with the
  language), and keeps doing so for items the platform adds after the menu is
  built by watching the menu's item-added notification.
- **The audit.** The accessibility audit walks a running app by process id
  (`AXUIElementCreateApplication`, never System Events) and prints JSON
  findings: an interactive element with no role, label, identifier, readable
  value or action, and an identifier repeated within one window. A secure
  field's value is never read or printed. The system's own menu and the
  window server's own items are left out.
- **Privacy UI** keeps full accessibility (labels, roles, identifiers,
  keyboard); only scripting excludes it, and a secret's value stays hidden
  from accessibility as a secure field hides it.
## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|---------------|-------|----------|
| scripting-001 | script-compilation-and-execution, success-result-value | A source string that returns the text "hello" | A success result carrying "hello" |
| scripting-002 | success-result-value | A source string that returns the number 42 | A success result carrying "42" — the scripting engine stringifies the numeric result |
| scripting-003 | success-value-nilable | An empty source string | Compiles and executes; returns a success result carrying an absent value |
| scripting-004 | runtime-failure-result | A source string that raises an error with message "boom" and number -1728 | A runtime-failed result whose message contains "boom" and whose number equals -1728 |
| scripting-005 | runtime-failure-fallback-values | An error description with no message or number entries | message equals "unknown error", number equals `0` |
| scripting-006 | compile-failure-result | A source string for which compilation itself fails | A compile-failed result (this path is documented as unreachable in practice by the reference test suite's own comment; the case exists purely as a defensive catch — see Design Decisions) |
| scripting-007 | result-value-equality | Two success results, each carrying the same textual value | They compare equal |
| scripting-008 | runner-caller-thread | The script-running operation invoked from a background execution context | Executes and returns synchronously on that same background context, with no internal hop to another thread or queue |
| scripting-009 | caller-main-thread-marshaling | A background-context caller invokes the script-running operation without marshaling to the main thread, on a system version where the engine requires it | Documented as the caller's own responsibility; the operation performs no thread check or automatic marshaling |
| scripting-010 | command-default-behavior | A command base instance with no subclass override, asked to perform its default implementation | Returns an absent value |
| scripting-011 | command-result-propagation, command-return-type-freedom | A subclass override that returns the text "answer" | The default-implementation operation returns "answer" |
| scripting-012 | command-return-type-freedom | A subclass override that returns the number 42 | The default-implementation operation returns 42 |
| scripting-013 | command-result-propagation | A subclass override that returns an absent value | The default-implementation operation returns an absent value |
| scripting-014 | command-runs-on-serialized-context, command-default-implementation-bridges-context | A subclass override that records whether it observed the main thread, invoked through the default-implementation operation from the main thread | The override observes the main thread as true |
| scripting-016 | element-specifier-result, element-specifier-no-container-specifier, element-specifier-runs-on-serialized-context | The element-locator helper called with key "panes" and a unique-id closure returning "some-uuid", while the application's own class description resolves to a scripting class description | Returns a locator whose key is "panes", whose unique id is "some-uuid", and whose container locator is absent |
| scripting-017 | element-specifier-nil-fallback | The element-locator helper called while the application's own class description does not resolve to a scripting class description | Returns an absent value |
| scripting-018 | compose-merge-rules | Two fragments that each declare a suite with code `Whpt` and each extend the `application` class | One suite with code `Whpt` and one `application` class-extension holding both fragments' terms |
| scripting-019 | compose-deterministic | The same set of fragments composed twice, the second time given in reverse order | Byte-identical output both times |
| scripting-020 | compose-refuses-clashes | Two fragments that each define a class named `notation` | Fails, naming both fragment files and the class; writes no output |
| scripting-021 | compose-refuses-clashes | Two fragments that each define a command with the same name | Fails, naming both fragment files and the command; writes no output |
| scripting-022 | compose-refuses-clashes | Two fragments that give one four-character code to two different property names | Fails, naming both places and the code; writes no output |
| scripting-023 | compose-refuses-clashes | Two fragments that give one property name two different four-character codes | Fails, naming both places and the name; writes no output |
| scripting-024 | compose-refuses-bad-fragment | A fragment list naming a file that does not exist, and separately a fragment whose XML does not parse | Fails, naming the file; writes no output |
| scripting-025 | composed-dictionary-membership, feature-discovery-from-composition | An app whose composition sources construct one feature that has a fragment, beside a toolkit feature the app does not construct | The composed dictionary holds the base fragments and that feature's fragment, and not the unconstructed feature's |
| scripting-026 | composed-dictionary-membership | A fragment with no `feature` attribute | Included in every app's composed dictionary |
| scripting-027 | registry-serves-collection, delegate-routes-keys | A collection registered for key `notations` holding two elements, read as the application's `notations` | Both elements, in the collection's order |
| scripting-028 | registry-unique-id-lookup | A unique-ID specifier on a registered key whose value equals one element's unique ID | That element |
| scripting-029 | registry-unique-id-lookup | A unique-ID specifier on a registered key whose value is a number while the elements' unique IDs are text | No match; nothing raised |
| scripting-030 | registry-name-lookup | A name specifier on a registered key where two elements share that name | The first of them in the collection's order |
| scripting-031 | registry-make | `make new notation with properties {content:"x"}` on a collection with a make operation and a read-write `content` property | A new element whose content is "x" |
| scripting-032 | registry-make, registry-refusal-error | `make` with a property the collection does not declare, and separately with a read-only property | Refused with the operation-not-supported-for-key error naming the class; nothing is made |
| scripting-033 | registry-refusal-error | `delete`, `duplicate` or `move` on a collection that supplies no such operation | Refused with the operation-not-supported-for-key error and a message naming the class |
| scripting-034 | registry-set-property, registry-refusal-error | Set a read-only property, and separately set a read-write text property to a number | Each refused with the operation-not-supported-for-key error naming the class; the value is unchanged |
| scripting-035 | registry-set-property | Set a declared read-write text property to text | The element's property holds the new value |
| scripting-036 | unknown-key-default-error | The application object asked for a key no feature registered | The platform's default unknown-key error reaches the script; the app keeps running |
| scripting-037 | standard-suite-commands | `make new` for a class no registered collection claims | Handled by the scripting bridge's own create command |
| scripting-038 | coverage-report | An app that composes a feature with no fragment and no scripting registration, and an app-target file declaring a script-command subclass | JSON naming the feature once with both gaps and naming the file; exit status non-zero |
| scripting-039 | ax-audit-findings | A window holding a button with no label and no identifier, and two elements sharing one identifier | Findings for the missing label, the missing identifier and the repeated identifier, each naming the window |
| scripting-040 | ax-audit-secure-value | A window holding a secure text field with a value typed into it | The field is audited for role, label and identifier; its value is neither read nor present anywhere in the output |
| scripting-041 | ax-audit-system-items | An app whose menu bar includes the system's own menu | No findings for the system's menu or its items |
| scripting-042 | ax-menu-identifiers | A main menu item "New Window" under the "File" menu, and an item added to that menu after it was built | Identifiers `menu.file.new-window` and the added item's path identifier |
| scripting-043 | window-visible-property | A registered window with visible key `sessionsVisible`, hidden; the script reads the property, sets it to true, reads it, sets it to false and reads it | false, then true with the window on screen, then false with the window ordered out |
| scripting-044 | window-show-hide-commands | The show command, then the hide command, for a registered window; then the show command for a window no feature registered | The window shown, then hidden; then an error whose message names the window as not available, with nothing shown |
| scripting-045 | window-show-never-activates | Another app frontmost; the script runs the show command for a registered window | The window is on screen and the other app is still frontmost |

A prior vector verified that a command-base instance handed to the scripting
bridge's arbitrary-thread event dispatch compiles with no concurrency-safety
diagnostic under strict concurrency checking. That guarantee is a compile-time
property of the command base's declared concurrency escape hatch (see Platform Notes and Design Decisions), not an independently
observable input/output behavior, so it is not restated as a numbered vector
here.

## Edge Cases

- **Empty AppleScript source** (null/empty input): the script-running operation MUST compile and execute an empty source string successfully, returning a success result carrying an absent value — the underlying scripting engine treats empty source as a valid, no-op script rather than a compile failure.
- **Script produces no textual result** (boundary of success-result-value): when the executed script's own result value is absent, the script-running operation MUST still return a success result carrying an absent value rather than promoting the absence of a value to a compile-failed or runtime-failed result.
- **Extreme or unusual error numbers** (boundary values): AppleScript/OSA error numbers span the full range of a signed integer, including negative codes (e.g. -1728); the script-running operation MUST pass the error description's number through unmodified, with no range validation or clamping.
- **Concurrent calls to the script-running operation** (concurrent access): each call constructs and owns its own scripting-engine instance with no state shared internally, so concurrent calls from independent threads MUST NOT corrupt one another's result; the operation's own documented guidance nonetheless notes that the underlying scripting engine may require all such calls to land on the main thread on some system versions, a requirement the operation does not enforce (see caller-main-thread-marshaling).
- **Concurrent command-handling invocations on one command-base instance** (concurrent access): because the command-handling override is isolated to a single serialized execution context and the scripting bridge always dispatches command handlers on the main thread, invocations MUST be serialized by that context's own executor; the component adds no further locking because none is needed.
- **Default-implementation operation invoked off the main thread** (error state, outside the stated contract): the bridge onto the serialized execution context MUST trap — a fatal runtime error, not a catchable error or a returned value — because the safety of that call rests on the documented assumption that the scripting bridge always invokes command handlers on the main thread when the script suite is registered with the host application, not on a runtime-checked precondition.
- **The application's own class description is not a scripting class description** (error/unavailable-dependency state): the element-locator helper MUST return an absent value rather than trapping or constructing a malformed locator.
- **Compile failure path** (error state): a source string for which compilation itself fails MUST route to a compile-failed result; the reference test suite's own comment documents this path as unreachable in practice, since the underlying scripting engine accepts any string and defers all parse/tokenizer errors to execution — the case exists purely as a defensive catch against a documented-nullable construction step, not because any known input currently exercises it.
- **Duplicate element names** (boundary of registry-name-lookup): when two elements of a registered collection share a name, a name specifier MUST resolve to the first of them in the collection's order, never to an error or to both; a script that must tell them apart uses the unique ID.
- **Unique ID of the wrong type** (invalid input): a unique-ID specifier whose value's type differs from the elements' unique-ID type (a number where the IDs are text) MUST answer no match, as a script sees any missing element, and MUST NOT trap or coerce the value.
- **A command whose feature the host has not registered** (unavailable-dependency state): the command MUST fail with a cannot-perform error whose message names the missing feature, and return no value. It MUST NOT report success after doing nothing. This holds for commands that only hide, clear or list, as well as for those that open something: a script that runs a command against a host without that feature is told so.
- **Unregistered key** (invalid input): a key on the application object that no feature registered MUST fall through to the platform's default undefined-key handling, an unknown-key error for the script, and MUST NOT crash the app.
- **A composition that constructs a feature with no fragment** (missing input): the composed dictionary simply lacks that feature's terms and the coverage check reports the feature as missing a fragment; the composer itself fails only on a fragment it was asked to read and could not.
- **A secure text field in the audit** (privacy boundary): the audit MUST still check the field's role, label and identifier, and MUST NOT read its value, even to report the value as missing.
- **A window shown by script whose content cannot load** (unavailable backing service): showing it MUST still succeed and the window MUST show its own empty or unreachable state; its visible property answers true.
- **Setting a window's visible property to a non-boolean** (invalid input): the bridge coerces or refuses the value before the router sees it; the router MUST NOT change the window for anything but a boolean.
- **Offline / disconnected state**: Not applicable — none of the three primitives perform network I/O. An AppleScript run through the script-running operation may itself address another application or a network resource, but any such failure surfaces through that script's own error/return value and is reported through the ordinary runtime-failed/success path, not through a distinct offline case in this component.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `source` | text | none (required) | The AppleScript source text the script-running operation compiles and executes. |
| `key` | text | none (required) | The application element key declared in the host app's scripting definition (e.g. `panes`, `projectTabs`, `projectWindows`, `terminalSessions`), passed to the element-locator helper. |
| `uniqueID` | a closure returning text, called on the serialized main execution context | none (required) | Closure the element-locator helper calls, on that context, to obtain the addressed element's unique id string. |
| command-handler override | a subclass override returning an open result value, isolated to the serialized main execution context | returns an absent value | The subclass hook a caller overrides on the command base to implement one scriptable command; the base class's own implementation is the default when unoverridden. |

## Deep Linking

Not applicable: none of the three primitives register a URL scheme or route. The scripting bridge's own event-based command dispatch is a distinct, non-URL addressing mechanism, and it is specified in full above under Behavioral Requirements.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `scripting.unknownError` | unknown error | The script-running operation's fallback substitution for the message when the error description carries no error-message entry (see runtime-failure-fallback-values) |

The key above is synthetic, for this table only: the string is a raw literal
returned directly to callers, not looked up from any string table, resource
bundle, or locale-aware API. This is the only hardcoded, user/caller-visible
string across the three given primitives, and it is a plain fact about the
current implementation, not a gap — there is no localization mechanism in
this component at all.

## Accessibility Options

Not applicable: none of the three primitives render a visual or interactive surface, so there is no contrast, motion, font-size, or other accessibility-preference surface for this recipe to define.

## Feature Flags

Not applicable: no feature-flag check (e.g. a remote-config lookup or a hand-rolled flag check) appears in any of the three given primitives.

## Analytics

Not applicable: none of the three given primitives emit an analytics/telemetry event or call an analytics client.

## Privacy

Not applicable: none of the three given primitives collect, store, or transmit any data. The script-running operation passes a caller-supplied AppleScript source string through to the underlying scripting engine and returns its result or error to the caller without persisting, logging, or transmitting either; the element-locator helper passes a caller-supplied key and unique-id value into the locator it constructs, with the same no-persistence, no-transmission characteristics.

## Logging

Not applicable: none of the three given primitives call a logger or any other diagnostic-output API.

## Platform Notes

- **SwiftUI**: A SwiftUI app still reaches Cocoa Scripting through AppKit, not through any SwiftUI-specific API — `NSApplication`, `NSScriptCommand`, and `NSScriptSuiteRegistry` sit underneath a SwiftUI `App`/`Scene` lifecycle exactly as they do under an `NSApplicationDelegate`-based app. `MainActorScriptCommand` and `applicationElementSpecifier` need no adaptation; the only SwiftUI-specific concern is where the app registers its `.sdef` and constructs its scriptable object graph (typically still in an `NSApplicationDelegateAdaptor`).
- **Compose (Kotlin Desktop/Android)**: there is no OS-level AppleEvent/Cocoa Scripting equivalent on these platforms. A Compose Desktop port has no direct analog to `NSAppleScript`; a Compose Android port has no analog to either piece — Android's nearest comparable surface is an `Intent`-based or `Binder`/AIDL IPC command dispatcher that a port would have to design from scratch, with its own thread-marshaling story (e.g. posting to the main `Looper` via `Handler.post` in place of `MainActor.assumeIsolated`).
- **React/Web**: browsers provide no OS-level scripting/automation bridge comparable to Apple Events. The nearest analogs are a browser extension's `runtime.sendMessage`/native-messaging host, or a page's own `postMessage`-based command dispatcher; either is sandboxed and permissioned very differently from Cocoa Scripting's AppleEvent model, so a web port is a different security surface, not a line-for-line translation.
- **AppKit / UIKit**: this is the source platform. `AppleScriptRunner.swift` (Foundation-only) wraps `NSAppleScript(source:)`/`executeAndReturnError` into the `Result` enum. `MainActorScriptCommand.swift` (AppKit) supplies the `NSScriptCommand` base class and the `applicationElementSpecifier(key:uniqueID:)` helper, both bridging onto the main actor via `MainActor.assumeIsolated` and a private `final class Box: @unchecked Sendable` to satisfy Swift 6 region isolation for the captured `self`/closure/result (see Design Decisions). Beside it, `containedElementSpecifier(key:container:uniqueID:)` builds the unique-id specifier of an element held by another scriptable object (a chat message of a chat window, a field of an AI provider) from the container's own `objectSpecifier` and class description, over the same Box bridge. UIKit has no Cocoa Scripting/AppleEvent equivalent; none of this recipe applies to an iOS target. `AppleScriptRunner.Result` is declared `@frozen`, fixing its three cases as part of the type's binary-stable public contract (**result-value-equality**). `MainActorScriptCommand` declares itself `@unchecked Sendable`, because its superclass `NSScriptCommand` carries mutable state and is not itself `Sendable` (**command-runs-on-serialized-context**, **command-default-implementation-bridges-context**); its subclasses restate it (`ScriptWindowCommand`, `HubScriptCommand`, and the apps built on the framework). AgenticDeveloperHubSDKMacOS's own commands subclass `MainActorScriptCommandBase` instead, the same bridge on a class that declares no `Sendable` (a command never leaves the main thread, since the bridge carries it in the Box). Under `SWIFT_STRICT_CONCURRENCY: complete` a module's whole-module (Release) build resolves an inherited `@unchecked Sendable` by file order: once it has type-checked an `NSScriptCommand` subclass that declares no `Sendable`, every later subclass restating `@unchecked Sendable` fails with "inherits an unavailable 'Sendable' conformance", while one before it fails without the restatement ("must restate inherited '@unchecked Sendable' conformance"). So within one module the commands either all restate it or all declare none: AgenticDeveloperHubSDKMacOS declares none, and `MainActorScriptCommandBase` lives there, not beside `MainActorScriptCommand`. A command whose feature the host has not registered reports it through the base's `requireFeature(_:unavailable:)` (`errOSACantAssign` with the message), never a quiet success. A feature's `ScriptWindow` (the registry behind `open window`/`close window`) may name a `visibleKey`; `ScriptingRouter` then serves that key as the window's read-write `<window> visible` application property from the window's `present` and `close` closures, and `ScriptWindowVisibilityCommand` is the one base of every `show <window>`/`hide <window>` command (a subclass names only the window and the direction, because a dictionary's `<cocoa class>` names one class per command), answering `errOSACantAssign` "<window> is not available." when no feature registered the window. Showing goes through the feature's own non-activating path (`SingleWindowController.showWindow`, or `FloatingChooserPanelController.showWithoutActivating()` for a chooser panel).
- **WinUI 3**: Windows has no AppleScript/Apple Events equivalent, but it has a comparable automation surface: a COM Automation object (a `[ComVisible(true)]` class implementing `IDispatch`, registered so script hosts such as Windows Script Host's VBScript/JScript engines, or PowerShell via `New-Object -ComObject`, can drive it) is the closest analog to Cocoa Scripting's `.sdef`-declared, AppleEvent-dispatched command surface. For an `AppleScriptRunner` analog, `Microsoft.PowerShell.SDK`'s `PowerShell` class can compile and invoke a script string and capture output/errors via `PSDataCollection<PSObject>` and `ErrorRecord`, mirroring `.success`/`.compileFailed`/`.runtimeFailed`. For `MainActorScriptCommand`'s main-actor bridge, a WinUI 3 app's `DispatcherQueue` is the analog to the main actor: a base command class would capture the UI thread's `DispatcherQueue` and call `TryEnqueue` (or an `EnqueueAsync` helper) to marshal `performMain()`'s equivalent onto the UI thread — but `TryEnqueue` enqueues asynchronously by default, so a port preserving `performDefaultImplementation()`'s synchronous return-value contract must block on completion (e.g. via a `TaskCompletionSource`) rather than assume synchronous main-thread execution the way `MainActor.assumeIsolated` does.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/Scripting/` | confirmed (1.2.0) |
| macos | `tools/apple/compose_sdef.py` | planned |
| macos | `tools/apple/scripting_features.py` | unverified |
| macos | `tools/apple/scripting_coverage.py` | planned |
| macos | `tools/apple/ax_audit.py` | unverified |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/UI/AppShell/Scripting/ScriptingAppDelegate.swift` | planned |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/UI/AppShell/Scripting/ScriptableElementCollection.swift` | planned |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/UI/AppShell/Scripting/StandardScriptCommands.swift` | planned |

## Design Decisions

### Advisory main-thread requirement is not enforced

**Decision**: `AppleScriptRunner.run(_:)` performs no thread check, assertion, or automatic dispatch to the main thread before calling `NSAppleScript(source:).executeAndReturnError`; the main-thread requirement is stated only in a doc comment as guidance to the caller.

**Rationale**: the doc comment itself states the requirement varies by macOS version, so a hard-coded thread assertion here would fail closed on versions where the restriction does not apply, and forcing an internal dispatch to main would turn every call into an implicitly asynchronous operation, breaking the synchronous, directly-returned `Result` contract every existing caller relies on.

**Approved**: pending

### `.compileFailed` is kept as a defensive case despite being unreachable today

**Decision**: `AppleScriptRunner.Result` keeps a `.compileFailed` case even though `AppleScriptRunnerTests`' own comment states `NSAppleScript(source:)` never returns `nil` in practice — parse/tokenizer errors surface later, through `.runtimeFailed`.

**Rationale**: `NSAppleScript(source:)` is declared as a failable initializer (`NSAppleScript?`), so the type system requires a `nil` case regardless of today's observed behavior; naming that case explicitly is cheaper and clearer than force-unwrapping and asserting an invariant that a future Foundation change could silently invalidate.

**Approved**: pending

### Fail-fast main-actor trapping instead of a runtime-checked precondition

**Decision**: both `MainActorScriptCommand.performDefaultImplementation()` and `applicationElementSpecifier(key:uniqueID:)` bridge onto the main actor with `MainActor.assumeIsolated`, which traps if invoked off the main thread, rather than a runtime check that returns an error or `nil`.

**Rationale**: Cocoa Scripting's own contract guarantees `performDefaultImplementation()` is always invoked on the main thread when the script suite is registered in the app's `Info.plist`; trapping converts a violation of that guarantee into an immediate, loud failure at the call site instead of letting undefined AppKit/main-actor state propagate silently, consistent with [adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377).

**Approved**: pending

### Box-based Sendable bridging instead of an `@unchecked Sendable` closure

**Decision**: both main-actor bridging call sites wrap their captured state and result in a private, file-local `final class Box: @unchecked Sendable` rather than marking the capturing closure itself `@unchecked Sendable`.

**Rationale**: per `MainActorScriptCommand.swift`'s own comment, `assumeIsolated`'s `sending` closure parameter rejects captures of a non-final `@unchecked Sendable` `self` under Swift 6 region analysis, but a `final class @unchecked Sendable` Box holding `self` (and, for `applicationElementSpecifier`, the `key`, `uniqueID`, and result) satisfies the region checker; this is the codebase's one standing pattern for this bridge, applied twice, rather than two independent workarounds.

**Approved**: pending

### Hardcoded, never-localized "unknown error" fallback

**Decision**: `AppleScriptRunner.run(_:)` substitutes the literal English string "unknown error" for a missing `NSAppleScript.errorMessage` value rather than a localized string, a nil message, or a different fallback.

**Rationale**: `runtimeFailed(message:number:)`'s `message` is typed as a non-optional `String`, so some literal value is required when the dictionary entry is absent; no localization layer exists anywhere in this component's three files for this or any other string (see Localization), so the fallback is plain, hardcoded English by default rather than by a deliberate localization decision.

**Approved**: pending

### The dictionary is composed from per-feature fragments, not written per app

**Decision**: each feature ships one `<Feature>.sdef-fragment` beside its code; `tools/apple/compose_sdef.py` merges the base fragments with the fragments of the features an app constructs, found by `tools/apple/scripting_features.py`, and the XcodeGen template `ComposedScriptingDictionary` runs it as a post-build phase that writes `Contents/Resources/Scripting.sdef` before signing.

**Rationale**: a hand-written dictionary per app is five copies of the same terms that drift; one fragment per feature keeps a feature's terms beside its code, and deriving the list from the composition sources means nothing lists an app's features twice. Deterministic output and refused clashes make a composed dictionary reviewable and keep one script working against every app that composes the feature.

**Approved**: pending

### One application delegate base routes every scripting key

**Decision**: `ScriptingAppDelegate` is the base class of every AppDelegate and owns the app's `ScriptingRouter`; `value(forUndefinedKey:)`, `setValue(_:forUndefinedKey:)`, `forwardingTarget(for:)`, `application(_:delegateHandlesKey:)` and the scripting KVC entry points (`value(withUniqueID:inPropertyWithKey:)`, `value(withName:inPropertyWithKey:)`, `insertValue(_:inPropertyWithKey:)`, `insertValue(_:at:inPropertyWithKey:)`, `removeValue(at:fromPropertyWithKey:)`) route to the router.

**Rationale**: Cocoa Scripting resolves a key on `application` by asking `NSApp`, which hands any key its delegate claims to the delegate; putting the routing in one base class means no app writes a scripting accessor and no collection needs a `valueIn<Key>WithUniqueID:` method, and an unknown key still reaches `NSObject`'s default, an unknown-key error rather than a crash.

**Approved**: pending

### A generic element registry instead of per-collection accessors

**Decision**: a feature registers a `ScriptableElementCollection` (key, class name, elements, optional make/delete/duplicate/move, declared properties) in `AppFeature.registerScripting(with:)`; the router answers lookups and the Standard Suite commands `ScriptMakeCommand`, `ScriptDeleteCommand`, `ScriptDuplicateCommand`, `ScriptMoveCommand` and `ScriptSetCommand` call it, falling back to `NSCreateCommand`, `NSDeleteCommand`, `NSCloneCommand`, `NSMoveCommand` and `NSSetCommand` for anything no collection claims. `set` on a property of a registered collection's element goes through the router, so the collection's declared read-only and type rules apply to it as they do to a key-value write.

**Rationale**: the lookup, validation and refusal logic is the same for every collection, so writing it once removes a class of per-feature bugs; refusing with `NSOperationNotSupportedForKeyScriptError` naming the class tells the script author what the model does not support instead of silently doing nothing.

**Approved**: pending

### `quit` names its own command class, and stops a modal first

**Decision**: the Standard Suite's `quit` names `ScriptQuitCommand`, an `NSQuitCommand` subclass whose implementation calls `NSApp.terminate(nil)`, so the delegate's `applicationShouldTerminate` runs as for the Quit menu item; the `application` class has no `responds-to quit`. When a modal session is running, the command stops it with `.abort` and terminates from the default run-loop mode, which runs only after every modal session has ended; a modal that reads `.abort` treats it as not completed.

**Rationale**: `NSQuitCommand` has no implementation of its own, so once a script command had loaded the dictionary a later `quit` reached `NSScriptCommand`'s do-nothing default and was dropped; a `responds-to` would hand the command to `NSApplication`'s undeclared handler instead. AppKit refuses to terminate inside `runModal` ("User canceled", -128), so a launch-time alert would otherwise make every scripted quit fail.

**Approved**: pending

### Coverage and accessibility are checked by scripts, not by review

**Decision**: `tools/apple/scripting_coverage.py` reports per app the features missing a fragment or a registration and the app-target files carrying scripting code, and exits 1 while anything is missing; `tools/apple/ax_audit.py --pid N` audits a running app's accessibility by pid and prints JSON findings, never reading a secure field's value.

**Rationale**: both properties are mechanical and easy to lose in review; a deterministic script that emits structured output can gate each phase and shrink to empty when the work is done. The audit goes by pid because several identically named copies of an app can run and because resolving by name brings the app forward.

**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | Performance |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |

`should-separate-ui-logic-and-data` **passed**: each of the three pieces has exactly one
job — `AppleScriptRunner` only compiles/executes AppleScript source and
structures the outcome, `MainActorScriptCommand` only bridges Cocoa
Scripting's dispatch onto the main actor, and `applicationElementSpecifier`
only builds one kind of `NSScriptObjectSpecifier` — with no UI, persistence,
or networking code mixed into any of them. `must-unit-test-business-logic` is
**partial**: `AppleScriptRunnerTests.swift`, `MainActorScriptCommandTests.swift`
and `ApplicationElementSpecifierTests.swift` (all under `Tests/.../Scripting/`)
cover every vector except these skipped ones: scripting-005 (the fallback
branch needs an error dictionary with no message or number, which NSAppleScript
never supplies), scripting-006 (`NSAppleScript(source:)` never returns nil),
scripting-009 (main-thread marshaling is the caller's job and unobservable)
and scripting-017 (NSApp's class description always resolves in a running
application). `should-return-typed-errors` **passed**: `AppleScriptRunner.run(_:)`
never drops a compile or runtime failure — every failure path returns a
distinct, inspectable `Result` case; nothing is caught and discarded.
`must-not-block-main-thread` is **partial**: `AppleScriptRunner.run(_:)` executes
synchronously and can block whichever thread calls it for the duration of
the AppleScript's execution, with no timeout and no async variant; the
component leaves avoiding a main-thread block entirely to the caller (see
`caller-main-thread-marshaling`). `should-fail-gracefully-in-production-loudly-in-debug` is **partial**:
`applicationElementSpecifier` degrades safely to `nil` when its AppKit
dependency is in an unexpected state, but it and
`MainActorScriptCommand.performDefaultImplementation()` both trap via
`MainActor.assumeIsolated` if ever invoked off the main thread — a
deliberate fail-fast choice (see Design Decisions) that satisfies
[adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377) but not this check's literal
"without crashing" bar.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.4.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.4.0 | 2026-12-08 | Mike Fullerton | Window visibility: a registered window that names a visible key gets a read-write <window> visible application property served by the router, and show/hide commands share one base over the window's own present and close; showing never activates the app; containedElementSpecifier for elements held by another scriptable object (applescript-read-write phase 5); quit names ScriptQuitCommand, which terminates as the Quit menu item does and stops a running modal session with .abort first (phase 10) |
| 1.3.1 | 2026-12-08 | Mike Fullerton | The macOS framework's commands moved to MainActorScriptCommandBase, which declares no Sendable; MainActorScriptCommand and its subclasses are unchanged, and the two share one main-actor bridge (a restated @unchecked Sendable had failed Release builds depending on file order). A command whose feature the host has not registered reports an error |
| 1.3.0 | 2026-12-06 | Mike Fullerton | Composed dictionary from per-feature fragments (compose_sdef.py, scripting_features.py, ComposedScriptingDictionary), ScriptingAppDelegate routing, the element registry and Standard Suite commands, the coverage check and the AX audit with the identifier and menu-identifier rules; vectors scripting-018..042 and new edge cases |
| 1.2.0 | 2026-11-18 | Mike Fullerton | screenshot window refuses a window excluded from screen capture |
| 1.1.1 | 2026-11-15 | Mike Fullerton | Conformance tests added (AppleScriptRunnerTests.swift extended, ApplicationElementSpecifierTests.swift, 12 of 16 vectors); unit-test-coverage now partial. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to system/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
