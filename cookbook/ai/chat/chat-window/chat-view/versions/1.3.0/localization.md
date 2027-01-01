
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| n/a (literal) | `Type a message...` | Composer placeholder text shown while the field is empty |
| n/a (literal) | `Send` | Accessibility description on the send button's icon |

Both listed strings are plain literals in source — the composer placeholder `"Type a message..."` and the send icon's accessibility description `"Send"` — and neither is routed through a localization lookup, so neither reaches a string catalog.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `chat.error.retry` | `Retry` | The control on an error row that records the turn it failed on |

The empty state's message and each suggestion are supplied by the host, already localized; the view does not translate them.
