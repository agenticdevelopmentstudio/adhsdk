
| State | Source | Consumer | Direction | Mechanism |
|-------|--------|----------|-----------|-----------|
| app name | Host | `TriggerRowPresenter` | one-way | `ActivityHostNames.appName`, passed with the call |
| daemon name | Host | `TriggerRowPresenter`, `UsageCollector` | one-way | `ActivityHostNames.daemonName` |
| log subsystem | Host | `UsageCollector` | one-way | `ActivityHostNames.logSubsystem`, read once when the collector is built |

