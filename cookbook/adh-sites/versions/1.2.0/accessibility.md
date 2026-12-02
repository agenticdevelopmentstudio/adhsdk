
- Tables carry accessible names: "Sites", "Archived sites", "Data", "Log streams", "Files".
- Every icon-only button has an accessible name that names the site or key it acts on (`Open <site>`, `Archive <site>`, `View <key>`, `Clear <key>`, "Site settings"); every decorative icon is `aria-hidden`.
- Disabled buttons whose reason matters carry their tooltip on a wrapping element, because a disabled button receives no pointer events.
- Menu triggers announce the current value: `State: <label>`, `Visibility: <label>`.
- Settings fields are labelled: inputs through `Label htmlFor`, the radio groups by `aria-label` ("Theme", "Access", "Starting point"), each switch and span select by its own `aria-label`; the slug fields set `aria-invalid` when refused and `aria-describedby` to their hint.
- The arranger's columns are sections named "Elements", "Page" and "Settings"; each row's name button reports its selection with `aria-pressed`; drag has a keyboard path in Move up, Move down and the palette's click-to-add; each prop's data key input is named `<label> data key`; a required prop's * is hidden and "(required)" read instead.
- The gallery's tiles are radio items; each thumbnail is `inert` and `aria-hidden`, so the tile reads as its name.
- Each upload row names its progress bar `Uploading <name>` and its buttons `Cancel <name>` and `Dismiss <name>`; the Files drop zone sets `aria-disabled` on a site that is not active.
- Destructive acts go through `AlertModal` confirms; leaving a changed form goes through `UnsavedChangesAlert`.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. Whether `text-apt-green` on `bg-apt-green/15` and `text-apt-orange` on `bg-apt-orange/15` (the state control), and the `text-apt-text-dim` captions, meet WCAG AA contrast in both themes cannot be read from the source; a measurement of the resolved token values in the light and dark themes would settle it.

