
- Tables carry accessible names: "Sites", "Archived sites", "Data", "Log streams".
- Every icon-only button has an accessible name that names the site or key it acts on (`Open <site>`, `Archive <site>`, `View <key>`, `Clear <key>`, "Site settings"); every decorative icon is `aria-hidden`.
- Disabled buttons whose reason matters carry their tooltip on a wrapping element, because a disabled button receives no pointer events.
- Menu triggers announce the current value: `State: <label>`, `Visibility: <label>`.
- Settings fields are labelled: inputs through `Label htmlFor`, the radio groups by `aria-label` ("Theme", "Access"), each switch and span select by its own `aria-label`; the slug field sets `aria-invalid` when refused and `aria-describedby` to its hint.
- Destructive acts go through `AlertModal` confirms; leaving a changed form goes through `UnsavedChangesAlert`.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. Whether `text-apt-green` on `bg-apt-green/15` and `text-apt-orange` on `bg-apt-orange/15` (the state control), and the `text-apt-text-dim` captions, meet WCAG AA contrast in both themes cannot be read from the source; a measurement of the resolved token values in the light and dark themes would settle it.

