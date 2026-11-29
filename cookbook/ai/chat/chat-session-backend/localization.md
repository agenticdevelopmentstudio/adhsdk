
- **unsupported-operation-string**: `UnsupportedOperation.widgets` carries a hardcoded English `errorDescription`, "This chat has no interactive widgets to respond to.", with no localization lookup. This is a user-facing error string stated as a fact.
- **forwarded-failure-text**: `messageFailed` and `transportError` pass the session's `ChatError.message` through unchanged, so their language is whatever the session produced.

