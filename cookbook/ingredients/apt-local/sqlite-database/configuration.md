
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `timeout` (both open functions) | seconds, `float` | `DEFAULT_TIMEOUT`, 60.0 | How long the connection waits for another connection's lock before failing. |
| `clock` (`apply_migrations`) | function returning `str` | `utc_now` | The time recorded for each applied migration. |

There is no setting, environment variable or file the helper reads.
