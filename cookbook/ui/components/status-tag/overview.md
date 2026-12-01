
The shared `StatusTag` in `@adh-sdk/ui`: a small pill that shows a status word with a leading dot. The source comment says it follows the "Status pill" card in the ADH Sites elements mockup (`.pill`): "a rounded pill with a leading dot, both in the tone's colour, and a soft tint for the tones that carry a state."

It takes a family `Tone` from `lib/tone`, so the caller decides which tone a status word maps to; the component holds no status-word vocabulary of its own. The seven tones are `neutral`, `muted`, `accent`, `blue`, `orange`, `success` and `error`. `neutral` and `muted` draw a border and text only; the other five add a 10 percent tint of the tone color as background.

The module exports the `StatusTag` component and `statusTagVariants`, the class-variance-authority function that builds its class string. `StatusTag` is a stateless presentational `span`. Unlike `Badge`, it takes three props only (`status`, `tone`, `className`) and does not spread other `span` props.

