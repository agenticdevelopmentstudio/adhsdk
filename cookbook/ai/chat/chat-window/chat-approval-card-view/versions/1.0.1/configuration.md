| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `message` | chat message | required | A message with role approval; its approval detail carries request id, tool, summary, reason, expiry and state |
| `maxWidth` | Number | required | The width offered; the card takes 85% of it |
| `onApprove` | callback (optional) | not set | Receives the card's message when `Approve` is clicked |
| `onDeny` | callback (optional) | not set | Receives the card's message when `Deny` is clicked |
