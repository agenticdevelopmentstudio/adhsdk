
**Decision**: A pane is a window, not a tab of the app's window.
**Rationale**: A pane has its own tabs and its own profile, which is what an
extension calls a window. Its real window can hold other panes, so an extension
cannot close it.
**Approved**: pending

**Decision**: An extension's load goes through the pane.
**Rationale**: The pane then knows which page the tab was sent to: the page it was
waiting for does not load over the new one, and the page-close rule sees the
change.
**Approved**: pending

