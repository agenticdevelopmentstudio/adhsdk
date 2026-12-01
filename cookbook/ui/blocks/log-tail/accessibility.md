
- **log-role**: The list MUST have the `log` role with `aria-live` set to `polite`, so new lines are announced without interrupting.
- **log-name**: The log region's accessible name is `title`; with no `title` the region has no accessible name.
- **list-focusable**: The list has `tabIndex` 0, so Tab reaches it and the arrow, Page and Home/End keys scroll it natively.
- **focus-ring-visible**: A keyboard-focused list MUST show the ring described under **focus-ring**.
- **glyph-hidden**: The kind glyph is `aria-hidden`; the sequence number, time and text remain readable.
- **jump-button-name**: The jump button's accessible name comes from its visible text "Jump to latest"; its arrow icon is `aria-hidden`.
- **jump-button-keyboard**: The jump button is a native button, so Tab reaches it and Enter or Space activates it.
- **kind-announced**: NEEDS REVIEW: Not implemented in source. A row's kind is carried by its glyph and color, and the glyph is hidden from assistive technology, so a screen reader hears an error line the same as an info line; `data-kind` is not an accessible property. Settling it needs a decision on whether a hidden text prefix or label per kind is wanted, tested with a screen reader.
- **touch-target-size**: NEEDS REVIEW: Not implemented in source. The jump button is the shared extra-small size, 24px tall with 8px side padding; LogTail sets no larger target, though the shared Button grows to a floor an ancestor sets through the `--adh-button-min-height` and `--adh-button-min-width` variables (both default to 0px) and nothing here sets them. Settling it needs a decision on whether 24x24 CSS px (WCAG 2.2) or 44x44 (Apple HIG) applies to a floating control in a dense operator view.
- **contrast-ratio**: NEEDS REVIEW: Not implemented in source. Text, glyph and tint colors are theme tokens (`apt-text-muted`, `apt-text-dim`, `apt-red`, `apt-green`, `apt-blue`, `apt-orange`) and the numbers and times use the dim color at 12px; whether any theme meets 4.5:1 needs measured token values per theme.

