
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `url` | file URL | `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock` | Lock file; the same path for every product that shares the account store |
| `timeout` (`withLock`) | `Duration` (the engine's `lockTimeout` is a `Duration`) | none; the engine passes its `lockTimeout`, `.seconds(30)` | How long a waiter polls before it throws `.timedOut` |
| poll interval | milliseconds | 25 | Fixed; not configurable |
| file mode | octal | 0600 | Fixed; the open flags are `O_RDWR`, `O_CREAT` and `O_CLOEXEC` |
| `lock` (engine) | `any ClaudeCredentialLocking` | `ClaudeCredentialLock()` | The injected lock; tests pass a recording lock |

