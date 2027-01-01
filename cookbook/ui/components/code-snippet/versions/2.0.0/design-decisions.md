
**Decision**: The code renders as plain text with no syntax highlighting.
**Rationale**: The source comment states that `ui` cannot import a highlighter, so the shared layer stays dependency-free and any highlighting has to live outside it.
**Approved**: pending

**Decision**: The block scrolls sideways and never wraps (`overflow-x-auto` on the `pre`, `whitespace-pre` on the `code`).
**Rationale**: The source comment describes "a bordered monospace block that scrolls sideways", following the mockup's `pre.code`, so that command lines and indentation keep their shape.
**Approved**: pending

**Decision**: A `wrap` option wraps long lines inside the box instead, and the block always carries `min-w-0`.
**Rationale**: In a dialog's grid, a long command's min-content width widened the whole dialog and gave it a horizontal scrollbar; wrapping in place keeps the command readable in a narrow surface, and copying still reads `code` itself, so the pasted command is unchanged.
**Approved**: pending

**Decision**: The language label and the copy button are absolutely positioned over the block, and the `pre` reserves `6rem` of right padding instead of laying them out in a header row.
**Rationale**: The overlay keeps the block a single bordered surface as in the mockup; the fixed padding is a trade-off that works only while the label is short, which is why a long language name can collide with code.
**Approved**: pending

**Decision**: The copy button is the shared `CopyButton` with the fixed label `Copy code`, and the text is supplied by a getter reading `code` at click time.
**Rationale**: Every copy affordance stays one component, and the getter form is the shared button's own contract; it also means an empty `code` copies nothing.
**Approved**: pending

**Decision**: The language is a display label only and has no effect on rendering or copying.
**Rationale**: Without a highlighter there is nothing for it to select; the source renders it in a `span` and uses it nowhere else.
**Approved**: pending

