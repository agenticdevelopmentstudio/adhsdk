**Decision**: The row collapses itself when the reasoning finishes unless the reader has toggled it.
**Rationale**: While the model thinks, the text is the only sign of progress, so it is open. Once the answer starts, the reasoning is background and should give the answer the space. Respecting an explicit reader toggle keeps a row they chose to read from closing under them.
**Approved**: pending

**Decision**: The label counts whole seconds, rounded, with a floor of 1.
**Rationale**: The mockup reads `Thought for 3 s`. A label of `0 s` would read as no thinking at all, which is misleading for a row that exists.
**Approved**: pending

**Decision**: The row has no timestamp and no bubble.
**Rationale**: It is not a message the assistant sent; the answer bubble below it carries the time. Drawing it as a bubble would make the working look like speech.
**Approved**: pending
