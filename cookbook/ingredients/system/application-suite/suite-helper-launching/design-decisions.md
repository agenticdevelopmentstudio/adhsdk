
**Decision**: A launch opens a new instance from the helper's URL only after finding none running from that URL.
**Rationale**: Launch Services matches a running app by bundle id, so with another copy of the same id running elsewhere it would hand back that copy; checking by URL first and then asking for a new instance always starts the embedded copy and never a second one of it.
**Approved**: pending
