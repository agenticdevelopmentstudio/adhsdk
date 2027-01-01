| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `message` | chat message | required | A message with role thinking; its `text` is the body and its thinking detail's duration is the label's source |
| `maxWidth` | Number | required | The width offered; the row takes 85% of it |
| `isExpanded` | Boolean (optional) | not set | Host-supplied expanded state; when set it counts as a reader choice |
| `onToggle` | callback (optional) | not set | Receives the row id and the new expanded state on each reader toggle |
