
- **Decision**: Draw a fixed-height striped placeholder instead of leaving the image's space empty or showing the broken-image glyph.
  **Rationale**: The source comment states a missing file never collapses the layout or shows the browser's broken-image glyph, and that 150px is the mockup's height for the box.
  **Approved**: pending

- **Decision**: Give the placeholder `role` of `img` and the alt text as its label, and hide its visible text.
  **Rationale**: The source comment states `alt` "also names the placeholder box"; hiding the visible "Image unavailable" text keeps the figure's name equal to the author's alt text instead of announcing it twice.
  **Approved**: pending

- **Decision**: Remember the `src` that failed and derive the failed state from it, instead of clearing a flag in an effect or keying the component on `src`.
  **Rationale**: The source comment reads "A new src gets a fresh attempt." Deriving the state leaves the figure mounted and attempts a new `src` on its first render, with no stale frame; an effect that reset a flag would show the box for one render (see the failure-on-src-change edge case).
  **Approved**: pending

- **Decision**: Treat an absent `src` the same as a failed load, through one `showImage` test.
  **Rationale**: The `src` doc comment states "Absent means the file is not available", and the site renderer adapter relies on it by passing no `src` for a refused or unknown file.
  **Approved**: pending

- **Decision**: Load lazily and decode asynchronously.
  **Rationale**: The source comment calls the image "lazily loaded"; asynchronous decoding keeps large images off the main thread. The source states no reason beyond the attributes themselves.
  **Approved**: pending

