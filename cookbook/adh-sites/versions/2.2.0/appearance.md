
- **Corner radius**: Dialogs and confirms the `@adh-sdk/ui` components' own; part blocks and the inactive notice `rounded-lg`; code spans `rounded`.
- **Padding**: Every pane `p-6`; part blocks `p-4`; theme choices `p-2.5`.
- **Font**: The title row's title as the detail header draws it; section headings in the settings dialog (phase 5) `text-sm font-semibold`, and the interim settings pane's card titles likewise; the summary line, table feet and captions `text-xs`; slugs, data keys, file paths and stream names in the mono face.
- **Background**: Code spans and the JSON viewer `bg-apt-surface-2`; the inactive notice the warning callout's.
- **Foreground/Text**: Primary text `text-apt-text`, secondary `text-apt-text-muted`, tertiary `text-apt-text-dim`; the summary line's lifespan in its tone, as in **tone-colours**; the Deletes column and the Danger zone heading `text-apt-red`; the state icon green for active and orange for inactive.
- **Border**: The Danger zone `border-apt-red/40`, under a divider; the chosen theme option `border-apt-gold`; a field `border-apt-red` while it carries an error; the Files pane, while files are dragged over it, a gold dashed outline (`outline-dashed outline-apt-gold`) on `bg-apt-surface-2`.
- **Shadow**: None of its own; dialogs and menus use the `@adh-sdk/ui` components' own.
- **Min/Max size**: From phase 5, the settings dialog and the wizard take their size and narrow-window behaviour from their block recipes (settings-dialog `one-fixed-size`, and **wizard-dialog** for the wizard); the wizard's step track fits on one line. Tables fill the pane. The span select `w-32`; the days input `w-20`; the JSON viewer `max-h-[60vh]`. The arranger's columns are `minmax(0, 13rem)`, `minmax(0, 1fr)` and `minmax(0, 17rem)` from `md`; a gallery thumbnail frame is `h-28`.

All colours are the family's `apt-*` tokens; the feature sets no raw colour. Badges, buttons, menus, dialogs, tables, switches, radio groups, inputs, selects, the callout, the select hint, the empty state, the button bar and the table skeleton are the `@adh-sdk/ui` components.
