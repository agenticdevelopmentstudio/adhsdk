
**Decision**: The path is computed from the home and the group id rather than asked of `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`.
**Rationale**: The computed path is the same in a sandboxed and an unsandboxed process, follows a scratch home, and can be tested without the entitlement; it is the path the system uses for the group container.
**Approved**: pending
