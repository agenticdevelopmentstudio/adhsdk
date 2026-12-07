| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `client` | `AgentClient` | none, required | Loads the log, runs Undo and supplies the live feed |
| `labels.caller` | `(String) -> String` | identity | Display text for a caller name |
| `labels.trigger` | `(String) -> String?` | `notice` reads `on arrival`, others nil | Display text for a trigger kind |
| `labels.undoCaller` | `String` | `Agent Activity` | The caller name sent with Undo |
| `labels.unavailableText` | `String` | `The agent isn't available.` | Shown when the load fails |
