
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

