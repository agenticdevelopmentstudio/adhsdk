
- **Corner radius**: 8px (`rounded-lg`) on the outer box; each placeholder carries the Skeleton primitive's own 6px radius (`rounded-md`).
- **Padding**: 12px on every side (`p-3`).
- **Font**: Not applicable: the component renders no text.
- **Background**: The outer box has no background of its own; each placeholder is the Skeleton primitive's `apt-surface-2` fill.
- **Foreground/Text**: Not applicable: the component renders no text or icons.
- **Border**: 1px, `apt-border` (the neutral border/divider token).
- **Shadow**: None.
- **Min/Max size**: Header placeholder 16px tall (`h-4`) at one third of the width (`w-1/3`); each row 28px tall (`h-7`) at full width (`w-full`); 8px gap between placeholders (`gap-2`). The box's overall width comes from its container and from `className`.

**Design tokens**: the `apt-*` classes are semantic tokens the host project's Tailwind config must define; each maps to a platform-neutral color role:
- `apt-border`: neutral border/divider color (the outer box)
- `apt-surface-2`: secondary surface fill (each placeholder, through the Skeleton primitive)

