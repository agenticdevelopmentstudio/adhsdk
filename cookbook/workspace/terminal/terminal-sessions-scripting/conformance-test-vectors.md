
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| terminal-sessions-scripting-001 | make-in-named-pane, make-name | `make new (terminal session) with properties {pane id:P, name:"build"}` on a loaded terminal pane P | A new session named "build" in P; the reply is its specifier. |
| terminal-sessions-scripting-002 | rename, select | Set `name` to "x", then `selected` to true | The sidebar shows "x", and the pane shows it. |
| terminal-sessions-scripting-003 | send-text | `send text "echo hi" & return to S`, then read `contents of S` | `contents` ends with "hi". |
| terminal-sessions-scripting-004 | delete-closes | `delete` the last session of a pane | `errAEEventFailed`; the session stays. |
| terminal-sessions-scripting-005 | private-listed, private-words-refused | Read `private` and `contents` of a private pane's session | `private` is true; `contents` fails with `NSOperationNotSupportedForKeyScriptError`. |
| terminal-sessions-scripting-006 | private-no-command | `send text "ls" to` a private session | `NSOperationNotSupportedForKeyScriptError`; nothing typed. |
| terminal-sessions-scripting-007 | make-at-container | `make new (terminal session) at P with properties {name:"x"}`, P a loaded terminal pane | A new session in P; its `pane id` is P's id. |
| terminal-sessions-scripting-008 | make-name | `make new (terminal session) with properties {name:"   "}` | `errAEEventFailed`; the count of terminal sessions is unchanged. |
