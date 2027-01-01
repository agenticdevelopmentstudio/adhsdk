
- **Corner radius**: none; the grid draws no box of its own.
- **Padding**: none.
- **Font**: none; text inherits from the context.
- **Background**: none (transparent).
- **Foreground/Text**: none; inherited.
- **Border**: none.
- **Shadow**: none.
- **Min/Max size**: no constraints on the grid; each track has a minimum of 0 and shares the width by fraction.

Layout is `grid grid-cols-1 gap-3` (a `0.75rem` gap in the Tailwind default scale), with `sm:[grid-template-columns:var(--cols)]` taking over from the `sm` breakpoint. The `--cols` value is `minmax(0,1fr)` repeated once per column, with one track `minmax(0,2fr)` for `wide-first` or `wide-last`.

