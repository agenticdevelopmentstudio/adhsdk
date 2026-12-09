
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| chat-window-scripting-001 | make, windows | `make new chat window` | A chat opens behind the front app; the reply is `chat window id …`. |
| chat-window-scripting-002 | provider-checked | Set `provider of chat window 1` to "No Such Provider" | `errAEEventFailed`, naming the providers. |
| chat-window-scripting-003 | model-checked | Set `model of chat window 1` to its own model | Nothing changes. |
| chat-window-scripting-004 | in | `get messages in "no-such-id"` | `-1728`. |
| chat-window-scripting-005 | interrupt | `interrupt chat in chat window 1` with no reply under way | No error; nothing changes. |
| chat-window-scripting-006 | chat-visible | Set `chat visible` to false | Every chat window closes. |
| chat-window-scripting-007 | send-refusals | `send message ""` | `errOSACantAssign`. |
