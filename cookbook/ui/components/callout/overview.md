
The shared `Callout` in `@adh-sdk/ui`: a note for passing information rather than errors. The source comment says it follows the "Callout" card in the ADH Sites elements mockup (`.callout`) and is "the Alert look, narrowed to three tones". It is a bordered, tinted box with a heavier left edge in the tone's color and a leading icon in the same color. Three tones are offered through a `tone` prop: `info` (default), `success` and `warning`.

The component takes an optional `title` (a bold first line), optional `children` (the body) and an optional `className`. It is stateless and presentational. The module exports the `Callout` component, the `CalloutTone` type and `calloutVariants`, the class-variance-authority function that builds the box's class string. The sibling Alert recipe is linked in `related`.

