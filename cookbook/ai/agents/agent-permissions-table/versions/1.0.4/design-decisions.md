**Decision**: Rows are groups of tools, not single tools, and a cell sets every tool in its group.
**Rationale**: Decision 12: a notices agent has about twenty tools, and a person decides by what a tool does ("change global rules"), not by its name. Groups keep the table to five or six rows.
**Approved**: pending

**Decision**: A group lists only the tools the daemon reports, and a reported tool in no group goes to `Other`.
**Rationale**: It lets one group table serve daemons with different tool sets (the open questions about `respond_to_notice` and the denylist tool's name) and means a new tool is never silently ungoverned.
**Approved**: pending

**Decision**: The view reports a choice and makes no request.
**Rationale**: The host owns the client and the reload after a write, and the view stays a pure function of what it was last given; a failed write is repaired by the next update.
**Approved**: pending

**Decision**: `Mixed` is a disabled first item that exists only while the cell is mixed.
**Rationale**: A popup must show a title for its current state, and a title that is not a choice must not look like one; a disabled, selected item gives the title without offering it.
**Approved**: pending

**Decision**: The cell does not mark overrides; `Use default (<default>)` names the default instead.
**Rationale**: The mockup shows plain values; showing the default in the clearing item tells the reader what clearing will do, which is the only decision the mark would inform.
**Approved**: pending
