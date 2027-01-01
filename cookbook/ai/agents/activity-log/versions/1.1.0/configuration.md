
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| database | `BoundedDatabase` | none, required | The host's database, passed to `ActivityLog.init(database:)`; roosterd passes its `events.sqlite` |
| undoTools | `[any AgentTool]` | none | `AgentHost` `init` parameter: tools only undo may run, never offered to a model or over MCP |
| limit | Int | caller's | `entries(limit:)`; `-1` returns all |
| agentId | String? | nil | `entries` filter |
| sessionId | UUID? | nil | `entries` filter |
| before, keepingAtMost | Date, Int | none | `prune` arguments; see the open question on `log-prune-schedule` |

