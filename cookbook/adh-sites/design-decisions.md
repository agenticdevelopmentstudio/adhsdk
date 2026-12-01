
- **Decision**: The feature is one mounted component that takes the workspace slug, the path below `/<workspace>/sites` and a `navigate` callback, and owns the grammar below that prefix.
  **Rationale**: The host keeps routing and URL building; the package keeps every view decision. The grammar is plain functions so the host's server page reads the same rules.
  **Approved**: pending

- **Decision**: The role decides the routes: a manager reads the ecosystem's manager routes and sees every control; a member reads the visitor list for the workspace handle and sees none.
  **Rationale**: The backend's visitor list is what a member may see, and the manager routes are what a manager may change, so the client never shows a control the backend would refuse.
  **Approved**: pending

- **Decision**: The feature keeps one clock, reset every 30 seconds by the scope provider, and every relative time is computed from it.
  **Rationale**: Every time on the page moves together, none is computed from `Date.now()` during render, and `untilText` never reads below `1 min` because a seconds count would be stale before the next tick.
  **Approved**: pending

- **Decision**: Settings Save sends one PATCH with only the changed fields, built by plain functions outside React.
  **Rationale**: The backend refuses an empty body, a partial body never overwrites a field changed elsewhere, and the rules are tested without a render.
  **Approved**: pending

- **Decision**: A view's writes are owned by the pane and shared with its header controls and banner, and the pane shows the most recent failure under the header.
  **Rationale**: The header controls are portalled into the detail header, where they cannot draw an error; one place for failures means one message, the newest.
  **Approved**: pending

- **Decision**: Creating a site is drawn but disabled, with the tooltip "Coming in the next release".
  **Rationale**: The create wizard belongs to the next phase; the disabled buttons keep the layout of the mockups and tell the reader where creation will be.
  **Approved**: pending

- **Decision**: The Archived card follows the path only towards open: the archived path unfolds it, and leaving that path does not fold it.
  **Rationale**: A reader who unfolded the card by hand keeps it open, while the rail's Archived row still always shows it.
  **Approved**: pending

- **Decision**: Log streams have no Clear, and Clear on data is disabled on a site that is not active.
  **Rationale**: The backend has no route to clear a log stream and refuses data writes on a site that is not active, so the controls match what the backend allows.
  **Approved**: pending

