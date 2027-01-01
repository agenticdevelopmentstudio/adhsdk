| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `client` | `AgentClient` | none, required | Every read, write and live stream |
| `agentId` | `String` | none, required | The agent whose model and sessions are shown |
| `title` | `String` | none, required | The window title before ` — <model name>` |
| `emptyState` | `ChatEmptyState` | none, required | What an empty transcript says, and its suggestions |
| `caller` | `String` | `Agent Chat` | The caller label sent with Undo |
| `onOpenSettings` | `() -> Void` | none, required | What the ⚙ button opens |
