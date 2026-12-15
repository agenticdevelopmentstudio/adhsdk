
- **Placeholder role**: SiteElementPlaceholder has `role="note"`, so the reason an element is missing is announced as a note.
- **Loading state**: The LiveSite skeleton container has `aria-busy="true"`.
- **Error state**: The LiveSite error note has `role="alert"`; the other notes carry no role.
- **Heading levels**: `title` renders an `h1`; `heading` renders an `h2`, `h3` or `h4` by its `level` prop (default 2) and throws `ElementShapeError` for any other level.
- **Image alternative text**: `image` requires `alt` (`requireString`); a missing `alt` draws the placeholder instead of an unlabelled image.
- **Table and progress names**: `table` passes the column labels as the table's `aria-label`; `progress-bar` passes its count text as the Progress `aria-label`.
- **Checklist status without color**: each checklist row has a glyph, a screen-reader-only `<status>: ` prefix and a `data-status` attribute, so status is not carried by color alone.
- **Decorative icons**: the file icon, the download arrow and the alert icons are `aria-hidden`.
- **Keyboard**: The renderer adds no focusable element of its own; keyboard behavior of links, the Download link and accordion triggers comes from the shared components and the anchors the adapters render.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. The source sets muted and dim text with the `text-apt-text-muted` and `text-apt-text-dim` tokens at `text-xs` and smaller sizes (placeholder, detail lines, footer) but does not check them against the 4.5:1 WCAG 2.1 AA ratio for any theme; a contrast audit of those tokens in each shipped theme would settle it.

