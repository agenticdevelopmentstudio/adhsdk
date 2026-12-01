
- **Role/trait**: The `figure` element carries the native figure semantics and its `figcaption` is the figure's caption. The image is an `img`; the unavailable box takes `role` of `img` so it is announced as an image.
- **Label requirements**: `alt` is a required prop. It is the image's alternative text and also the `aria-label` of the unavailable box, so the figure keeps its name when the file is missing.
- **Announce state changes**: Not applicable: the swap from image to box is silent and uses no live region. The box's visible text is `aria-hidden`, so assistive technology reads only the `alt` label.
- **Minimum tap target**: Not applicable: the component is not interactive.
- **contrast**: NEEDS REVIEW: Not implemented in source. The caption and the placeholder text use `text-apt-text-dim` on the page background and on the striped surface tokens, and the source asserts no contrast ratio. A measurement of the resolved token values in each theme against the 4.5:1 text threshold of WCAG 2.1 would settle it.

