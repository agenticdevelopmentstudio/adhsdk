
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `now` (each write function) | ISO-8601 UTC `str` | `apt_local.clock.utc_now()` | The time the write records. |
| `scope` (`upsert`) | `str` | the `project_id`, else `global` | The first part of a new record's `source_key`. |
| `layer` (`upsert`) | `str` | `raw` | The layer a new record belongs to. |
| `clock` (`open_store`) | function returning `str` | `utc_now` | The time the helper records for each migration it applies. |

There is no setting, environment variable or file the store reads.
