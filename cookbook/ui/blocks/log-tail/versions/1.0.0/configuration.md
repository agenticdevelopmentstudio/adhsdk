
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `lines` | `readonly LogTailLine[]` | (required) | The stream's lines in order. Each has `seq` (number, unique), `kind` ("info", "start", "ok", "warn" or "error"), `text` (string) and optional `at` (backend timestamp string or null). |
| `title` | `string` | `undefined` | Heading above the card and accessible name of the log region. |
| `numbered` | `boolean` | `true` | Show each line's `seq`, zero-padded to four digits. |
| `timestamps` | `boolean` | `true` | Show each line's `HH:MM:SS` in local time. |
| `maxLines` | `number` | `500` | Only the newest this many lines are kept. |
| `height` | `number \| string` | `320` | The most the list grows to before it scrolls; any CSS length, or pixels. |
| `emptyLabel` | `string` | `"No lines yet."` | Text shown when there are no lines. |
| `className` | `string` | `undefined` | Extra classes for the root element. |

The module also exports `formatLogTime(at)`, which returns `HH:MM:SS` in local time, or an empty string for a missing or unparseable value, and the `LogTailKind`, `LogTailLine` and `LogTailProps` types.

