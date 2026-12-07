| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `sets` | list of (id, title) | none, required | The columns, in order |
| `groups` | `[AgentPermissionGroup]` | none, required | The rows: a title and tool names each |
| `otherTitle` | `String` | `Other` | Title of the group that holds tools in no group |
| `onChange` | `(String, [String], ToolPermission?) -> Void` | not set | Receives each choice |
| `isEnabled` | `Bool` | true | Disables and dims the table |
