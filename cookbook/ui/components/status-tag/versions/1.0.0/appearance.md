
- **Corner radius**: fully rounded (`rounded-full`, a pill).
- **Padding**: `py-0.5` (0.125rem) vertical × `px-2.5` (0.625rem) horizontal.
- **Font**: `0.72rem`; the source sets no family, weight, case or letter spacing, so those are inherited from the surrounding text.
- **Background**: none for `neutral` and `muted`; a 10 percent tint of the tone color (`bg-apt-*/10`) for `accent`, `blue`, `orange`, `success` and `error`.
- **Foreground/Text**: `apt-text-muted` for `neutral`, `apt-text-dim` for `muted`, `apt-gold-bright` for `accent`, and the tone's own `apt-*` color for `blue`, `orange`, `success` and `error`. The leading dot takes the same color through `bg-current`.
- **Border**: 1px, solid by the Tailwind default; `apt-border` for `neutral` and `muted`, the tone's `apt-*` color for the others. For `accent` the border is `apt-gold` while the text is the brighter `apt-gold-bright`.
- **Shadow**: none.
- **Min/Max size**: no constraints; the pill is as wide as its content because it does not wrap. The dot is 0.375rem square.

Layout is `inline-flex items-center gap-1.5`.

