The client returns data and errors; it shows nothing.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (hardcoded) | `unreachable` | The error code when the transport throws; a host maps it to its own text |
| none (hardcoded) | `bad_reply` | The error code when a success body does not decode |
| none (hardcoded) | `http_<status>` | The error code when an error body has no code |

The messages inside `AgentClientError` are the daemon's own English text, or the transport's localized description. A host that shows its own text maps on `code` and `status`.
