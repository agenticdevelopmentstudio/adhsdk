
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `closableByPage` | `Bool` argument of `openTab` | `false` | Marks the new tab as opened by a script. The extension host passes `true`. |
| `tabs[].hadHistory` | optional `Bool` in the pane state's `tabs` JSON | absent in older lists, read as `true` | Whether the tab counts as navigated. |

