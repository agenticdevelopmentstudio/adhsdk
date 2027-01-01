
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| button-bar-001 | render-toolbar-role | Render ButtonBar with default props | Element has `role="toolbar"` |
| button-bar-002 | toolbar-aria-label | Render ButtonBar with default props | Element has `aria-label="Editing actions"` |
| button-bar-003 | toolbar-aria-label | Render ButtonBar with `ariaLabel="Custom"` | Element has `aria-label="Custom"` |
| button-bar-004 | children-slot | Render with `children={<div>Custom</div>}` | Custom content appears inside toolbar; preset actions are not rendered |
| button-bar-005 | preset-actions-flow, create-button | Render with `actions={{ onCreate: fn, ... }}` and `showCreate={true}` and `actions.onCreate` is defined | Create button with a leading add icon and "New" label renders |
| button-bar-006 | create-button | Render with `actions={{ onCreate: fn, createLabel: "Add", ... }}` and `showCreate={true}` | Create button renders with label "Add" |
| button-bar-007 | create-button | Render with `showCreate={false}` | Create button does not render |
| button-bar-008 | delete-button | Render with `actions={{ onDelete: fn, ... }}` and `showDelete={true}` and `actions.onDelete` is defined | Delete button with a leading delete icon and "Delete" label renders in the Button component's `destructive-ghost` variant |
| button-bar-009 | delete-button | Render with `showDelete={false}` | Delete button does not render |
| button-bar-010 | cancel-button | Render with `actions={{ onCancel: fn, ... }}` | Cancel button with a leading cancel icon and "Cancel" label renders |
| button-bar-011 | save-button | Render with `actions={{ onSave: fn, saving: false, ... }}` | Save button with a leading confirm icon and "Save" label renders |
| button-bar-012 | save-button | Render with `actions={{ onSave: fn, saving: true, ... }}` | Save button with a leading confirm icon and "Saving…" label renders |
| button-bar-013 | disable-cancel-by-flag | Render with `actions={{ canCancel: false, ... }}` | Cancel button has `disabled` attribute |
| button-bar-014 | disable-cancel-by-flag | Render with `actions={{ canCancel: true, saving: true }}` | Cancel button has `disabled` attribute |
| button-bar-015 | disable-save-by-flag | Render with `actions={{ canSave: false, ... }}` | Save button has `disabled` attribute |
| button-bar-016 | disable-save-by-flag | Render with `actions={{ canSave: true, saving: true }}` | Save button has `disabled` attribute |
| button-bar-017 | disable-delete-by-flag | Render with `actions={{ canDelete: false, ... }}` | Delete button has `disabled` attribute |
| button-bar-018 | disable-delete-by-flag | Render with `actions={{ canDelete: true, saving: true }}` | Delete button has `disabled` attribute |
| button-bar-019 | create-not-disabled-while-saving | Render with `actions={{ onCreate: fn, saving: true, ... }}` and `showCreate={true}` | Create button has no `disabled` attribute and remains clickable |
| button-bar-020 | save-disabled-styling | Render with `actions={{ canSave: false, ... }}` | Save button renders in the Button component's `ghost` variant with the muted text token (`apt-text-muted`) applied |
| button-bar-021 | invoke-callbacks | User clicks Create button | `actions.onCreate()` is invoked |
| button-bar-022 | invoke-callbacks | User clicks Cancel button | `actions.onCancel()` is invoked |
| button-bar-023 | invoke-callbacks | User clicks Save button while `actions.canSave` is `true` and `actions.saving` is `false` | `actions.onSave()` is invoked |
| button-bar-024 | invoke-callbacks | User clicks Delete button | `actions.onDelete()` is invoked |
| button-bar-025 | invoke-callbacks | User clicks Save button while it is disabled (`actions.canSave` is `false`) | `actions.onSave()` is NOT invoked |
| button-bar-026 | leading-content | Render with `leading={<span>Title</span>}` | Leading content renders before action buttons |
| button-bar-027 | class-override | Render with `className="custom-class"` | Custom class is applied to the toolbar element alongside base classes |
| button-bar-028 | render-vertical-separator | Render with `actions={{ onCreate: fn, onDelete: fn, ... }}` and `showCreate={true}` | A vertical separator renders between the Create button and the Delete button |
| button-bar-029 | render-vertical-separator | Render with `showCreate={false}` (or `actions.onCreate` undefined) | No vertical separator renders |
| button-bar-030 | render-spacer | Render with `actions={{ onDelete: fn, ... }}` | A flexible spacer element renders between the Delete button and the Cancel/Save group and expands to fill available horizontal space |
| button-bar-031 | preset-actions-flow, children-slot | Render with neither `actions` nor `children` provided | Toolbar renders with `role="toolbar"` and no buttons or content, only its border/background/padding |
| button-bar-032 | disable-delete-by-flag | Render with `actions={{ onDelete: fn, ... }}` and `canDelete` omitted, `showDelete={true}` | Delete button renders and has `disabled` attribute |
| button-bar-033 | invoke-callbacks, disable-cancel-by-flag | User clicks Cancel button while it is disabled (`actions.canCancel` is `false`) | `actions.onCancel()` is NOT invoked |
| button-bar-034 | invoke-callbacks, disable-delete-by-flag | User clicks Delete button while it is disabled (`actions.canDelete` is `false`) | `actions.onDelete()` is NOT invoked |
| button-bar-035 | delete-button | Render with `actions` that omits `onDelete` and `showDelete={true}` | Delete button does not render |
| button-bar-036 | view-panes-have-a-bar | A view pane (not an editor) whose record offers actions | The actions render as labelled buttons in the bar under the title row; none render in the title row or in table rows |
| button-bar-037 | bar-under-title-row | A detail on the shared host with a bar | The bar is inside the detail pane, directly under the title row, as wide as the pane |
| button-bar-038 | settings-at-the-right, ellipsis-opens-more | A view pane with Deactivate and Settings… | Deactivate sits at the left; "Settings…" sits at the right after the spacer; only labels that open something end in an ellipsis |
| button-bar-039 | row-actions-in-the-bar | A table with two rows selected and bar actions "Open" (one row) and "Delete…" (any) | No row draws an icon-only button; "Open" is disabled; "Delete…" is enabled and its confirmation names two rows |
