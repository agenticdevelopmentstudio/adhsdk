
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `on_progress` (`index`) | function | `None` | Called as the command embeds, with the two counts of its `embedded` event, `done` and `pending`. |
| `progress_interval` (`index`) | seconds | `None` | The least time between two calls of `on_progress`; progress-interval gives the one exception. |
| `clock` (`index`) | function | `time.monotonic` | What gives the time. |
| `model` (`search`, `status`) | path | `None` | Passed to the command as `--model`. |
| `ids` (`status`) | `bool` | `False` | Ask for one entry per held document. |
| `run` (every call) | runner | `run_command` | What starts the command. |

