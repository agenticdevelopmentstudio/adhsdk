
**Decision**: A page alone in its tab's history can close the tab, even one the
person opened.
**Rationale**: It is the HTML rule for a script-closable window, and it is what
an extension's or another app's "Close this tab" page needs.
**Approved**: pending

**Decision**: The navigated value is stored, and an entry without it counts as
navigated.
**Rationale**: A restored engine's history is empty, so without the value every
restored tab would look like a one-page tab. Nothing in an old entry says the
tab was not browsed through. Refusing wrongly costs the person one click;
closing wrongly loses a tab.
**Approved**: pending

**Decision**: A page counts as one the tab held when it commits, not when it is
asked for.
**Rationale**: The rule is about a tab that holds, and has always held, the one
page. A mistyped first address was never held, so correcting it leaves a
one-page tab.
**Approved**: pending

**Decision**: Who opened a tab is not stored.
**Rationale**: The restored pane loads the page itself, as after a rebuild. A
popup that held one page can still be closed by it.
**Approved**: pending

