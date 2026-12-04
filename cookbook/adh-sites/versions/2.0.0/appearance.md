
- **Corner radius**: Settings and Data cards `rounded-xl`; theme choices `rounded-lg`; code spans `rounded`; the visibility trigger `rounded-full`.
- **Padding**: Every pane `p-6`; settings and Data cards `p-4`; theme choices `p-2.5`.
- **Font**: Pane headings `text-lg font-semibold`; card headings `text-sm font-semibold`; table and card captions `text-xs`; slugs, data keys and stream names in the mono face.
- **Background**: Cards `bg-apt-bg`; code spans and the JSON viewer `bg-apt-surface-2`; the state control's face `bg-apt-green/15` when active and `bg-apt-orange/15` when inactive.
- **Foreground/Text**: Primary text `text-apt-text`, secondary `text-apt-text-muted`, tertiary `text-apt-text-dim`; lifespan tones as in **tone-colours**; the Deletes column, Archive menu row and Danger zone heading `text-apt-red`; Activate row actions `text-apt-green`.
- **Border**: Cards `border-apt-border`; the Danger zone `border-apt-red/40`; the Archived card's foot `border-t border-apt-border`; the chosen theme option `border-apt-gold`; the slug field `border-apt-red` while it carries a slug error.
- **Shadow**: None of its own; dialogs and menus use the `@adh-sdk/ui` components' own.
- **Min/Max size**: The Site column `minmax(10rem, 2fr)`; the data key and stream columns `minmax(7rem, 2fr)`; the span select `w-32`; the days input `w-20`; the JSON viewer `max-h-[60vh]`; the settings grid is two columns from the `lg` breakpoint and one below it. The wizard dialog keeps one size on every step, from Starting point to Done: `min(60rem, 100vw - 2rem)` wide and `min(46rem, 90dvh)` high from `sm` (a sheet below it); the step track and header sit above a `DialogBody` that scrolls up and down, never sideways, and the footer sits below it. The step track fits on one line at that width. The arranger's columns are `minmax(0, 13rem)`, `minmax(0, 1fr)` and `minmax(0, 17rem)` from `md`; a gallery thumbnail frame is `h-28`.

All colours are the family's `apt-*` tokens; the feature sets no raw colour. Badges, buttons, menus, dialogs, tables, the disclosure, switches, radio groups, inputs, selects and the callout are the `@adh-sdk/ui` components.

