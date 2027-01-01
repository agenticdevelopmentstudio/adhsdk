
- **role-and-structure**: The row is an ordered list (`ol`) of list items, so the order and the count of steps are conveyed by the native list semantics.
- **current-step**: The `current` and `failed` steps carry `aria-current="step"`; no other step does, and when `current` is out of range no step does.
- **state-text**: A done or failed step is announced with hidden text (" (done)", " (failed)") because the tick and cross are `aria-hidden`; the `current` and `todo` states have no hidden text, the current one being carried by `aria-current` and a todo step by the absence of both.
- **decorative-parts**: The marks and the connectors are `aria-hidden`. A connector is itself a list item (`li`) with `aria-hidden`, so it does not add to the announced list.
- **not-colour-alone**: The state is shown by glyph and fill as well as colour: a tick for done, a cross for failed, a number on a filled circle for current and a number on an empty outline for todo.
- **keyboard**: Not applicable: the list has no interactive element, so it has no keyboard path to provide.
- **touch-target**: Not applicable: the marks are 20px but are not controls, so no tap or click target applies.
- **list-accessible-name**: The list takes no `aria-label` or `aria-labelledby` and has no accessible name of its own; the component forwards only `className`, so a host can only name it from outside the component. The site renderer's steps adapter passes no name either.
- **contrast-ratio**: NEEDS REVIEW: Not implemented in source. Behavior undefined. Contrast is not checked or asserted: the dim todo name (`apt-text-dim`) and the gold, red and green marks at 0.68rem against `apt-bg`, and the page-background glyph on the gold and red fills, depend on theme token values the component does not define. Measuring the token pairs in the light and dark themes would settle it.

