
This recipe composes three parts of the activity module. None of them has an ingredient of its own yet, so they are listed by type name.

| Name | rdid | Role | Required | Configuration |
|------|------|------|----------|---------------|
| `ActivityHostNames` | none yet | The value: the host's names | yes | `appName`, `daemonName`, `logSubsystem`, all three required |
| `TriggerRowPresenter` | none yet | Writes the settings notes and the permission advice | when the host shows the tracking settings | takes the value with each call that writes a name |
| `UsageCollector` | none yet | Logs a failed store operation | when the host captures usage | takes the value when it is built |

