
Dialog-level behavior that the shared `Dialog` primitive supplies (modal semantics, focus trap and restore, Escape and × closing, no dismissal by a click outside) is described in the Dialog ingredient and relied on here; the rows below state only what this block adds or depends on observably.

### Rows

- **row-per-item**: The dialog MUST render one row, in the order given, for each entry of `rows`, and each row MUST contain one checkbox.
- **row-label**: A row's checkbox MUST take its accessible name from the row's `label`.
- **row-label-display**: A row's `label` MUST be shown on one line, truncated with an ellipsis when it does not fit.
- **row-detail**: A row MUST show its `detail` beside the label when `detail` is present, and the detail MUST NOT shrink or truncate before the label does.
- **row-note-display**: A row MUST show its `note` on a line under the label when `note` is present.
- **row-note-description**: A row's checkbox MUST be described by the row's note when `note` is present, and MUST have no description when it is absent.
- **row-click-target**: Activating a row's label, detail or note MUST toggle that row's checkbox, because the whole row is the checkbox's label.
- **row-initial-state**: Each checkbox MUST open in the state its row's `checked` says.
- **row-disabled**: A row whose `disabled` is true MUST show its checkbox disabled and MUST NOT change state when activated.
- **row-ids-unique**: Row ids SHOULD be unique within `rows`. The rationale is in the Design Decisions entry on duplicate ids.

### State kept by the dialog

- **toggle-kept**: A toggle the reader makes MUST stay in place until the dialog closes, including across host re-renders that pass the same rows.
- **toggle-back-follows-row**: A row the reader has toggled back to the state its own `checked` says MUST again follow its `checked`, so a later change of that row's `checked` by the host MUST show in the box.
- **row-added-while-open**: A row the host adds while the dialog is open MUST open in the state its `checked` says and MUST NOT disturb the toggles of other rows.
- **close-forgets**: When `open` becomes false, the dialog MUST discard every toggle, the busy state and its own failure, so the next opening starts from the rows' `checked`.

### Confirming

- **confirm-label**: The confirm button MUST show `confirmLabel` while no confirm is running.
- **confirm-set**: Activating the confirm MUST call `onConfirm` once with a set holding the id of each row that is checked at that moment.
- **confirm-set-disabled-rows**: A disabled row that is checked MUST be in the set handed to `onConfirm`.
- **confirm-nothing-checked**: The confirm button MUST stay enabled when no row is checked, and MUST then call `onConfirm` with an empty set.
- **confirm-no-rows**: The confirm button MUST stay enabled when there are no rows, and MUST then call `onConfirm` with an empty set.
- **confirm-success-closes**: When `onConfirm` returns or resolves, the dialog MUST call `onClose` once.
- **confirm-failure-stays-open**: When `onConfirm` throws or rejects, the dialog MUST NOT call `onClose` and MUST stay open.
- **failure-text-error**: When the thrown value is an `Error`, the dialog MUST show its `message` above the buttons.
- **failure-text-other**: When the thrown value is not an `Error`, the dialog MUST show `failureMessage`, which defaults to "Something went wrong.".
- **failure-retry**: After a failure the list and both buttons MUST be enabled again, with the reader's toggles unchanged, so the confirm can be activated again.
- **failure-cleared**: A new confirm MUST clear the previous failure before `onConfirm` runs.
- **host-error**: The host's `error`, when it is non-empty, MUST be shown above the buttons while the dialog has no failure of its own, and the dialog's own failure MUST take precedence over it.
- **error-announced**: The error line MUST be exposed with the `alert` role.

### While the confirm runs

- **busy-label**: While `onConfirm` runs, the confirm button MUST show `busyLabel`, or `confirmLabel` when no `busyLabel` is given.
- **busy-buttons**: While `onConfirm` runs, the Cancel and confirm buttons MUST be disabled.
- **busy-list**: While `onConfirm` runs, every checkbox and the extra action MUST be disabled and MUST NOT respond to pointer or keyboard input, and the list's container MUST be exposed as busy.
- **busy-no-dismiss**: While `onConfirm` runs, the × MUST be hidden and neither Escape nor any other route MUST call `onClose`.
- **confirm-once**: A second activation of the confirm while `onConfirm` runs MUST be ignored.

### Cancelling

- **cancel-closes**: Activating Cancel, the ×, or Escape while no confirm runs MUST call `onClose` once and MUST NOT call `onConfirm`.
- **cancel-label**: The cancel button MUST read "Cancel".
- **outside-click**: A click outside the dialog MUST NOT call `onClose`.

### Header, empty state and extra action

- **title-shown**: The dialog MUST show `title` as its heading.
- **description-shown**: The dialog MUST show `description` below the title only when it is given.
- **empty-message**: With no rows, the dialog MUST show `emptyMessage` in place of the list when it is given, and MUST show no list and no message when it is not.
- **extra-action**: When `extraAction` is given, the dialog MUST show a button with its `label` below the list, or below the empty message, and activating it MUST call its `onClick`.
- **extra-action-disabled**: The extra action MUST be disabled when `extraAction.disabled` is true.

### Appearance and identification

- **list-scroll**: The list MUST scroll vertically once it is taller than 20rem (320 CSS pixels at the default root size), and the dialog MUST NOT grow past that for the list.
- **dialog-width**: The dialog MUST be at most 32rem (512 CSS pixels) wide unless the host's `className` overrides it, and `className` MAY override it where the rows need more room.
- **dialog-mark**: The dialog's content element MUST carry the `data-checkbox-list-dialog` attribute, which a host's tests use to find the shared dialog.
- **theme-tokens**: Every colour MUST come from an `apt-*` theme token class, never a raw colour value.

### Open questions

- **target-size**: NEEDS REVIEW: Not implemented in source. The box is 16 by 16 CSS pixels (`size-4`) and the row is its label with 8px of horizontal and 6px of vertical padding around one line of `text-sm` text, which the source does not measure against a minimum target size. Settled by a decision whether the row, not the box, is the target and by a measured height against the platform's target-size figure (44 by 44 points on Apple platforms, 48 by 48 dp on Android).
- **text-contrast**: NEEDS REVIEW: Not implemented in source. The detail, note, description and empty message use `text-apt-text-muted`, and the hover fill is `bg-apt-surface-2`, but the source does not state a contrast ratio for either pairing. Settled by computing the ratios of those tokens in the light and dark themes against WCAG 2.1 AA (4.5:1 for normal text).

