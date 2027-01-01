
**Decision**: StatusTag takes a family `Tone` and holds no mapping from status words to tones.
**Rationale**: The source comment says "the caller decides which tone a status word maps to"; `lib/tone` supplies the shared `Tone` type, so tag and sibling components share one tone vocabulary. The tag's own `cva` table maps each tone to its border, tint and text classes; it does not read `TONE_TEXT_CLASS` from `lib/tone`.
**Approved**: pending

**Decision**: `neutral` and `muted` carry no background tint, while the five state-carrying tones add a 10 percent tint.
**Rationale**: The source comment describes "a soft tint for the tones that carry a state"; the two quiet tones read as plain outlined text.
**Approved**: pending

**Decision**: The `accent` tone uses `apt-gold` for the border and tint but the brighter `apt-gold-bright` for the text.
**Rationale**: The source sets different tokens for border and text only on this tone; the reason is not stated, but the brighter text keeps the gold readable at 0.72rem.
**Approved**: pending

**Decision**: The dot is `aria-hidden` and filled with `bg-current`.
**Rationale**: It is decoration that repeats the tone, so it follows the text color automatically and is kept out of the accessibility tree, where the status word already carries the meaning.
**Approved**: pending

**Decision**: StatusTag takes only `status`, `tone` and `className`, and does not spread other `span` props, unlike `Badge`.
**Rationale**: The source declares a closed `StatusTagProps` interface. The cost is that a consumer cannot add an `id`, `title` or `aria-label` without wrapping it.
**Approved**: pending

**Decision**: The module exports `statusTagVariants` as well as `StatusTag`.
**Rationale**: The class builder can then style other elements with the same pill look.
**Approved**: pending

