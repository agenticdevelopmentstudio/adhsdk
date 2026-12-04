
- **render-toolbar-role**: Component MUST render with `role="toolbar"`.
- **toolbar-aria-label**: Component MUST accept and render an `ariaLabel` prop; the default MUST be `"Editing actions"`.
- **children-slot**: Component MUST accept a `children` prop to render arbitrary custom content, which takes precedence over preset actions.
- **preset-actions-flow**: When `children` is not provided and `actions` is provided, the component MUST render the preset editing action flow.
- **create-button**: When rendering preset actions and `showCreate` is `true` and `actions.onCreate` is provided, the component MUST render a button with a leading add icon and a label (default `"New"`, or `actions.createLabel` if provided).
- **delete-button**: When rendering preset actions and `showDelete` is `true` and `actions.onDelete` is provided, the component MUST render a button in the Button component's `destructive-ghost` variant with a leading delete icon and the label `"Delete"`.
- **cancel-button**: When rendering preset actions and `actions` is provided, the component MUST render a button with a leading cancel icon and the label `"Cancel"`.
- **save-button**: When rendering preset actions and `actions` is provided, the component MUST render a button with a leading confirm icon and the label `"Save"` or `"Saving…"` when `actions.saving` is `true`.
- **disable-cancel-by-flag**: The Cancel button MUST be disabled when `actions.canCancel` is `false` or `actions.saving` is `true`. `canCancel` is a required field of `actions` (see Configuration); there is no omitted-value case for it.
- **disable-save-by-flag**: The Save button MUST be disabled when `actions.canSave` is `false` or `actions.saving` is `true`. `canSave` is a required field of `actions` (see Configuration); there is no omitted-value case for it.
- **disable-delete-by-flag**: The Delete button MUST be disabled when `actions.canDelete` is not `true` (including when it is omitted) or `actions.saving` is `true`.
- **create-not-disabled-while-saving**: The Create button MUST NOT be disabled by `actions.saving`; unlike Delete, Cancel, and Save, it stays enabled and clickable through a save. See the Design Decision on Create during a save.
- **save-disabled-styling**: When the Save button is disabled, the component MUST switch it to the Button component's `ghost` variant and apply the muted text token (`apt-text-muted`).
- **render-vertical-separator**: When rendering preset actions and a Create button is present, the component MUST render a vertical separator (visual divider, marked `aria-hidden`) between Create and Delete/Cancel buttons.
- **render-spacer**: When rendering preset actions, the component MUST render a flexible spacer between Delete and Save/Cancel groups that expands to fill available horizontal space.
- **leading-content**: Component MUST accept a `leading` prop to render content before the action buttons or children.
- **class-override**: Component MUST accept a `className` prop that is merged with the base styling.
- **invoke-callbacks**: The component MUST invoke `actions.onCreate()`, `actions.onCancel()`, `actions.onSave()`, or `actions.onDelete()` when the respective button is clicked, and MUST NOT invoke a callback while its button is disabled.

### Where a button bar is used

- **view-panes-have-a-bar**: A detail that offers actions on its record MUST put them in a button bar, as labelled buttons, whether the detail is an editor or a view. They MUST NOT go in the title row ([adhsdk.ingredient.ui.blocks.detail-header](cookbook:7185bc91-0646-44c0-b4ea-e59e39946623), title-row-contents) and MUST NOT go in table rows. This extends the editor bar (Save / Cancel / Delete) to view panes.
- **bar-under-title-row**: The bar MUST sit inside the detail pane, directly under its title row, as wide as the pane ([adhsdk.recipe.ui.blocks.hierarchical-topic-detail](cookbook:0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8), place-button-bar-under-title-row).
- **settings-at-the-right**: A view pane whose record has settings that open as a dialog MUST put its "Settings…" button at the right end of the bar, after the spacer; the record's other actions sit at the left.
- **ellipsis-opens-more**: A bar button whose action asks for more before it acts (a dialog, a confirmation, a file picker) MUST end its label with an ellipsis ("Settings…", "Clear…", "Delete…", "Upload…"); one that acts at once MUST NOT.
- **row-actions-in-the-bar**: A table row MUST NOT carry icon-only buttons. Actions on rows MUST be labelled buttons in the pane's button bar that act on the selection: each is disabled while nothing it applies to is selected, and one that applies to a single row is disabled while more than one is selected. A destructive bar action on rows MUST confirm, naming how many rows it will change.
