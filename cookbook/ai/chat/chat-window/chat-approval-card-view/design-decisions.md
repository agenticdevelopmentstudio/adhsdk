**Decision**: Approve is the prominent button but is not bound to Return.
**Rationale**: The chat window's composer owns Return, and a reader typing a message must never approve a change by accident. The prominent drawing still tells the reader which button is the expected answer.
**Approved**: pending

**Decision**: A pending card expires itself at its deadline, and the host's state overrides it afterwards.
**Rationale**: The daemon times an approval out on its own clock, but the window may not hear of it at once. Showing live buttons for a request that can no longer be answered would invite a click that is certain to fail; the host's later state is still the truth.
**Approved**: pending

**Decision**: The approver value `user` is the one reserved name, shown as `you`.
**Rationale**: The card must say whether the reader or something else answered, and `Approved by you` reads better than a raw identifier. Every other caller is shown as given so a CLI or another app stays recognisable.
**Approved**: pending
