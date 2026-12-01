
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `log_tail.empty` | "No lines yet." | Default `emptyLabel` (overridable by the host) |
| `log_tail.jump_to_latest` | "Jump to latest" | Label of the button that appears while newer lines are unseen |

"Jump to latest" is hardcoded English with no override prop. The time is formatted as `HH:MM:SS` by hand in 24-hour form and does not follow the user's locale; it does follow the user's time zone. `title`, line `text` and `emptyLabel` are the host's to translate. The layout uses physical placement for the jump button (`right` and `bottom`) and right alignment for the number column, so a right-to-left layout is not mirrored.

