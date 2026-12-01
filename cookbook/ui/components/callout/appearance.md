
- **Corner radius**: `rounded-lg`.
- **Padding**: `0.625rem` (`py-2.5`) vertical × `0.875rem` (`px-3.5`) horizontal.
- **Font**: `text-sm`; the title adds `font-medium`; the body inherits the base weight.
- **Background**: the tone color at 10% opacity: `apt-blue/10`, `apt-green/10` or `apt-orange/10`.
- **Foreground/Text**: `apt-text` for the box and title; the icon alone takes the tone color.
- **Border**: 1px solid `apt-border` on top, right and bottom; the left edge is `3px` (`border-l-[3px]`) in the tone color.
- **Shadow**: none.
- **Min/Max size**: no constraints set; the box is as wide as its container because it is a block-level `flex` container, and the text column wraps inside it.

Layout is `flex items-start gap-2.5`. The icon is `size-3.5` (0.875rem) with a `mt-0.5` nudge so it sits against the first line of text.

