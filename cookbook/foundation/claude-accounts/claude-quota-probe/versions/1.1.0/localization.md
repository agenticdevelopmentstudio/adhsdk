
English literals with no localization table. They travel in a reading's `error_text`.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none) | `token invalid or expired` | A 401 or 403 |
| (none) | `no usage readings in response` | A reply with neither window (Status Line DTOs) |
| (none) | `no saved token` | A saved record with nothing to send |
| (none) | `login expired; Claude Code renews it when it next runs` | The current machine login's live token has expired |
| (none) | `[token]` | Stands in for a token found in an error's description |
| (engine) | the refresh error's `shortText`, or the engine error's description | A refresh or a live read that failed |
| (system) | the error's localized description | A transport failure; the system localizes it |

