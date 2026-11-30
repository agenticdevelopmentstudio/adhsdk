
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `PeriodicTriggerSource.init(interval:)` | `TimeInterval` (seconds) | none (required) | Delay before the first tick and between successive ticks |
| `ConnectivityTriggerSource.init(queue:)` | serial execution queue | new serial queue labelled `ConnectivityTriggerSource` | Queue on which path updates are delivered and the transition flag is updated |
| `ManualTriggerSource.fire(_:)` | `SyncKickReason` | none (required) | The reason to yield to the consumer |

| `StreamTriggerSource.init(connect:jitter:sleep:now:isUnauthorized:)` | closures | `jitter` up to 25 % of the backoff; `sleep` is `Task.sleep`; `now` is `ContinuousClock.now`; `isUnauthorized` answers `false` | `connect` opens the change stream; `isUnauthorized` names the errors that mean the credential was refused; the rest are injectable for tests. Delays: reconnect 1 s, error backoff 1 s doubling to 60 s, ready 600 s, unauthorized park 600 s, stable after 30 s |

No environment variables, settings keys, or other injected dependencies are read.
