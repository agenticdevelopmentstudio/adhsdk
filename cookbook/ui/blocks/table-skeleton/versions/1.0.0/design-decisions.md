
**Decision**: The placeholder takes the table's shape (a short header bar over full-width rows) rather than a spinner.
**Rationale**: The source comment states it: the pane must not jump when the rows arrive, so the loading state occupies the space the table will.
**Approved**: pending

**Decision**: `label` is required and is the root's accessible name on a `status` region.
**Rationale**: The pulsing blocks say nothing, so without a label a screen reader user would hear nothing while the table loads; the source makes the caller name what is loading ("Loading data").
**Approved**: pending

**Decision**: The row count defaults to 5 and is the caller's to set.
**Rationale**: A pane that usually holds few rows (the Sites list passes 3) can draw fewer placeholders, so the jump on arrival stays small.
**Approved**: pending

