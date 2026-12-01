
**Decision**: "At the bottom" is measured only in the scroll handler, never when lines arrive, with a 24px slop.
**Rationale**: The source comment says a burst of lines must not drag a reader back down from what they were reading. If the check ran on arrival, the new content would already have pushed the list away from the end, and the check would wrongly decide the reader had left it. The slop lets a reader a few pixels short of the end, from rounding or a partial line, still follow.
**Approved**: pending

**Decision**: Following and the unseen flag follow only the newest line's `seq`, not the line count.
**Rationale**: Keying the effect on the last `seq` means trimming to `maxLines` does not count as a new line, and a re-render with the same lines does nothing. The cost is that a replacement of the newest line in place with the same `seq` is not scrolled to or flagged.
**Approved**: pending

**Decision**: The following flag is a ref and the unseen flag is state.
**Rationale**: The following flag is read in the layout effect and written on every scroll event and never drives rendering, so a ref avoids a re-render per scroll event. The unseen flag decides whether the button appears, so it is state.
**Approved**: pending

**Decision**: The list scrolls by assigning `scrollTop` in a layout effect, not by smooth scrolling.
**Rationale**: Assigning before paint keeps the list from flashing to the old position, and a jump is instant, so no motion preference needs handling.
**Approved**: pending

**Decision**: A line's kind is shown by a decorative, assistive-technology-hidden glyph and color, and only error rows get a tint.
**Rationale**: The glyph and color match the ADH Sites mockup. Hiding the glyph keeps symbols such as the right-pointing triangle from being read aloud, at the cost of the open question on `kind-announced`.
**Approved**: pending

**Decision**: The time column is rendered, empty, when a line has no usable time, rather than omitted.
**Rationale**: An empty column keeps the glyph and text of every row aligned with rows that have a time. The source falls back to an empty string rather than the raw text because a raw value would be noise in a narrow column.
**Approved**: pending

**Decision**: `maxLines`, `height` and the default labels are fixed defaults of 500, 320 and "No lines yet.", and the lines are not virtualized.
**Rationale**: Capping at the newest 500 lines bounds the number of DOM rows, which is how the source keeps a long stream cheap without a virtual list. A host that needs more history raises `maxLines`.
**Approved**: pending

**Decision**: The shared Button, the shared timestamp parser and the shared `cn` helper are used rather than local code.
**Rationale**: The jump control matches every other button, and the backend's zone-less Postgres timestamps are parsed by the one module that knows that rule, so a line's time cannot be shifted by the viewer's offset.
**Approved**: pending

