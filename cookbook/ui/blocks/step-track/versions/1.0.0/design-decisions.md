
**Decision**: The state of a step is derived by an exported pure function, `stepTrackState`, rather than inline in the render.
**Rationale**: The source keeps it separate and exports it with the `StepTrackState` type, so the mapping from index, current and failed to a state can be tested and reused without rendering. This follows from the source structure; no comment states the reason.
**Approved**: pending

**Decision**: `current` of -1 means none has started, and `current` equal to the length of `steps` means all are done; both are legal and neither marks a step as current.
**Rationale**: The prop comment states both conventions. They let a host show a run before it starts and after it finishes without a separate flag, at the cost that `aria-current` is absent in both.
**Approved**: pending

**Decision**: `failed` applies to the current step only, with earlier steps staying done and later ones todo.
**Rationale**: The prop comment says "The current step failed: it shows a cross, in red", and the state function returns `failed` only at the current index. A run that fails stops there, so nothing later has started.
**Approved**: pending

**Decision**: The row wraps, and each connector shrinks to a short rule (14px minimum) instead of pushing a step off the edge.
**Rationale**: The source comment states "The row wraps on narrow widths, and each connector shrinks to a short rule rather than pushing a step off the edge." The step itself stays on one line (`whitespace-nowrap`) so a name is never broken in half.
**Approved**: pending

**Decision**: The tick and cross are read as words, not glyphs: the marks are `aria-hidden` and a hidden " (done)" or " (failed)" follows the name.
**Rationale**: The source hides the mark and says the state in words, so the glyph is not read aloud; no comment states the reason. The current and todo states have no hidden text; the source marks the current step with `aria-current="step"` instead. The hidden strings are hardcoded English, recorded under Localization as technical debt that affects the component's behaviour in other languages.
**Approved**: pending

**Decision**: Connectors are list items with `aria-hidden` rather than elements outside the list.
**Rationale**: A list may only contain list items, so the source makes each connector an `li` and hides it; the visible list count is therefore steps only. The source gives no comment; this follows from the markup.
**Approved**: pending

**Decision**: The component has no accessible name and no step-number text for the screen reader.
**Rationale**: The source takes no label prop and hides the number. This is recorded under `list-accessible-name` as a fact rather than invented as a requirement, because the source does not handle it.
**Approved**: pending

