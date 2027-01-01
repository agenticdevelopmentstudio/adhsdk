
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| search-client-001 | streams-at-once, stdin-closed | a child fed 20,000 lines of about 1,000 characters that writes 20,000 lines to stderr and echoes what it read | its exit status, its whole stdout and its whole stderr |
| search-client-002 | stderr-as-it-comes | a child that writes a stderr line and then waits for a file the callback makes | it ends; the callback got the line while the child ran |
| search-client-003 | stdin-closed | a child that exits at once without reading a large input | its exit status; no exception |
| search-client-004 | callback-raises | a callback that raises | the same exception; the child is dead and no thread of the call is left |
| search-client-005 | runner-contract | a path with nothing there, a directory, a file that cannot be executed | `SearchUnavailable` |
| search-client-006 | reason-from-event | exit 3, 2 and 4 with two error events | `SearchUnavailable`, `SearchFailed`, `SearchFailed`, each with the last event's reason |
| search-client-007 | reason-from-event | exit 1 with no error event | `SearchFailed` whose reason names 1 |
| search-client-008 | status-shape | exit 0 with nothing, text, a list, an object without `documents`, or two objects | `SearchFailed` |
| search-client-009 | status-call | a runner that records its arguments; `model` and `ids` each given and not | the arguments status-call gives; the printed object back |
| search-client-010 | status-ids | `ids` true and two document lines | the object with both under `ids` |
| search-client-011 | lines-by-newline | a `model` text holding U+2028 | the text whole |

