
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
| search-client-012 | index-call, index-summary | a generator of two documents, one with non-ASCII text and one with no `content` | the arguments index-call gives; two lines, each the document as JSON; the summary back |
| search-client-013 | progress-callback | two `embedded` events among other events, text, and events with a count missing or not a whole number | the callback gets the two pairs and nothing else |
| search-client-014 | progress-interval, clock-replaceable | an interval of 10; events at 0, 4, 9, 10, 15 and 19 seconds | the events at 0 and 10 as they come, and the one at 19 when the command has ended |
| search-client-015 | progress-interval | the last event passed on as it came; the command exits 4 with an event held | no second call for it; the held event, then `SearchFailed` |
| search-client-016 | index-summary | exit 0 with nothing, text, a list, a number, an object without `added`, or two objects | `SearchFailed` |
| search-client-017 | documents-read-first | documents that raise, or that JSON cannot hold | the exception; the command is not started |
| search-client-018 | search-call, search-results | two queries, one with every key and one with non-ASCII text and a newline; `model` given and not | the arguments search-call gives; two lines, each the query as JSON; the results back in order |
| search-client-019 | no-queries | an empty list; an empty generator; a command path with nothing there | `[]`; nothing started |
| search-client-020 | results-match-queries | results exchanged, one missing, none, one too many, one repeated, an unknown id, an id in the other Unicode form | `SearchFailed` |
| search-client-021 | result-shape | exit 0 with text, a list, an object without `id` or `hits`, `hits` that is an object, a hit without `entries` | `SearchFailed` |
| search-client-022 | queries-read-first | a generator; queries that raise, or that JSON cannot hold | the results in its order; the exception, and the command is not started |
| search-client-023 | reason-from-event | `search` that exits 3, 2, 4 and 1 | `SearchUnavailable`, and `SearchFailed` for the others, each with the reason |

