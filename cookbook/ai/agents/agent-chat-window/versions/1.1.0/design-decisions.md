**Decision**: No session is created when the window opens; the first send creates it (`LazyAgentChatSession`).
**Rationale**: Opening the window to look must not leave an empty session behind, and a lazy session lets the chat view be built once, before any session exists, instead of being rebuilt on the first send.
**Approved**: pending

**Decision**: The lazy session sends the first text only after the new session's transcript has loaded.
**Rationale**: A send before the load would be overwritten by the load's `transcriptLoaded`; waiting costs one local round trip and keeps the user's message and the turn in order.
**Approved**: pending

**Decision**: Approve and Deny send `by: "user"` (`ChatApprovalRow.localApprover`), while Undo sends the host's caller label.
**Rationale**: The person at the chat window is the user, and `user` is the name the approval card and the activity view both read as `you` (mockups 3 and 4: `Approved by you`, `approved by you`); the caller label there would read `Approved by Rooster app`, against the mockups. Undo's caller is recorded as the entry's actor label, where it tells the clients apart.
**Approved**: pending

**Decision**: The status row is one line, the counts and the tokens joined by ` · `.
**Rationale**: `ChatView.setStatus` takes one text; the mockup's two spans read the same joined, and the pure helper keeps the wording testable.
**Approved**: pending

**Decision**: A role is resolved locally, from the registry list, as `AgentModelChoice` does.
**Rationale**: The bar, the title and the popup then always agree, and one read of the registry serves all three instead of a `resolve` call per role.
**Approved**: pending

**Decision**: Choose Model… shows `AgentModelChoiceControl` in a popover rather than a menu of its own.
**Rationale**: The settings panel and the chat window then list the same items through the same control, so the two never disagree on what a role resolves to.
**Approved**: pending
