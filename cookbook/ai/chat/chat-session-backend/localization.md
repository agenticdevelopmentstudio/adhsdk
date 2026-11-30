
- **unsupported-operation-string**: `UnsupportedOperation.widgets` carries a hardcoded English `errorDescription`, "This chat has no interactive widgets to respond to.", with no localization lookup. This is a user-facing error string stated as a fact.
- **interrupted-reason-string**: `ChatSessionBackend.interruptedReason`, the `messageFailed` reason given to each queued send that `interrupt()` throws away, is the hardcoded English "Not sent: the reply was stopped first.", with no localization lookup. It is drawn as the failure line under the message.
- **closed-reason-string**: `ChatSessionBackend.closedReason`, the `messageFailed` reason given to the send in flight when the session closes before answering it, is the hardcoded English "Not answered: the chat was closed.", with no localization lookup. It is drawn as the failure line under the message.
- **forwarded-failure-text**: `messageFailed` and `transportError` pass the session's `ChatError.message` through unchanged, so their language is whatever the session produced.

