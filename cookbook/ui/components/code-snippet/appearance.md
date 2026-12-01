
- **Corner radius**: `rounded-lg` on the outer block.
- **Padding**: on the `pre`, `0.625rem` vertical (`py-2.5`) × `0.875rem` left (`px-3.5`), with the right side set to `6rem` (`pr-24`) for the overlay row.
- **Font**: mono family; code at `0.78rem` with relaxed line height (`leading-relaxed`); the label at `0.65rem`, uppercase, letter spacing `0.08em`.
- **Background**: `apt-surface-2` on the outer block; the `pre` is transparent.
- **Foreground/Text**: code in `apt-text`; the language label in `apt-text-dim`.
- **Border**: 1px (`border`), `apt-border`, on the outer block.
- **Shadow**: none.
- **Min/Max size**: no constraints; the block fills its container's width as a block-level `div` and never grows past it, because overflow scrolls inside the `pre`. The `pre` has `m-0`, so it adds no default margin.

The copy button itself is `size-6` (24px; the shared `Button` can raise that floor through its `--adh-button-min-height` and `--adh-button-min-width` custom properties when a surface sets them) and is described in [adc.recipe.ui.copy-button](cookbook:ecaba9e2-de10-45ac-80d8-398e9ab02626).

