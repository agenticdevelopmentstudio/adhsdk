
- **Root**: A `section` with `data-slot="log-tail"`, `min-w-0` so it can shrink inside a flex or grid parent, plus the host's `className`.
- **Title**: Extra-small (`text-xs`) medium-weight heading in the muted text color, 6px (`mb-1.5`) above the card.
- **Card**: A relatively positioned box with hidden overflow, `rounded-lg`, a 1px border in the theme border color and the theme background.
- **List**: Scrolls on both axes (`overflow-auto`), 8px vertical padding, monospace, `text-xs`, relaxed line height, `max-height` from `height`.
- **Row**: A flex row with a 10px (`gap-2.5`) gap and 12px (`px-3`) horizontal padding; an error row adds the red 10 percent background and red text.
- **Number column**: Right-aligned, `2.6em` wide, does not shrink, dim text color, not selectable.
- **Time column**: Does not shrink, dim text color; empty text when there is no time, though the column still takes its gap.
- **Glyph column**: `1em` wide, centered, does not shrink, colored by kind.
- **Text column**: Can shrink (`min-w-0`) with `white-space: pre`, so long lines do not wrap and the list scrolls sideways.
- **Empty state**: 12px horizontal and 4px vertical padding, dim text color.
- **Jump button**: A secondary-variant extra-small button (24px tall, 12px text, a 12px down-arrow icon) with a medium shadow, `absolute` at right 12px and bottom 10px.
- **Min/Max size**: Maximum list height is `height`; no minimum, no maximum width.

