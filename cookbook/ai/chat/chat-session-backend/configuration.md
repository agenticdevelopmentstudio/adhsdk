
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `session` | `any ChatSession` | none (required) | The chat engine to bridge. Its `events()` stream is subscribed once at construction. |
| `participantID` | `String` | none (required) | The participant that replies, status changes, drafts and tool calls are attributed to. Also the sender of replayed non-user messages. |
| `localParticipantID` | `String` | none (required) | The participant that replayed user messages are attributed to. The view model compares it with its own `localParticipantID` to choose which side a bubble lands on. |

The component reads no environment variable and no settings key. The inbound buffering policy is fixed at unbounded.

