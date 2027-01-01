
**Decision**: Callout is a separate component from Alert, with three tones (`info`, `success`, `warning`) and no error tone, no dismiss control and no `role`.
**Rationale**: The source comment says it is the Alert look narrowed to three tones "for passing information rather than errors", following the ADH Sites elements mockup.
**Approved**: pending

**Decision**: The tone drives three things at once: the left edge, the tint and the icon, with each tone mapped to its own icon glyph.
**Rationale**: The source comment describes a heavier tone-colored left edge and a leading icon in the tone's color; a distinct glyph per tone means the tone is not carried by color alone.
**Approved**: pending

**Decision**: `title` and `children` are rendered only when truthy.
**Rationale**: The source writes `title ? ... : null` and `children ? ... : null`, which keeps empty wrappers out of the DOM. A side effect is that a numeric `0` is dropped.
**Approved**: pending

**Decision**: The module exports `calloutVariants` and the `CalloutTone` type as well as `Callout`.
**Rationale**: The class builder lets other elements reuse the look, and the type lets consumers constrain their own props to the same three tones.
**Approved**: pending

**Decision**: The root is a plain `div` with no `role`, and the icon is `aria-hidden`.
**Rationale**: The source sets neither; a callout is read as ordinary content. The open question on `tone-announcement` records that this leaves the tone unannounced.
**Approved**: pending

