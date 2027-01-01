
Offline or disconnected state: not applicable to the dialog itself, which makes no network request. Whatever `onConfirm` sends is the host's, and a failure it throws is handled as in the failure rows below.

Concurrent access: not applicable beyond the confirm: the dialog is one component instance with state held in React, and a second activation while `onConfirm` runs is ignored (**confirm-once**).

- No rows, no `emptyMessage`: the body shows nothing for the list, any `extraAction` still shows, and the confirm stays enabled and returns an empty set (MUST; **empty-message**, **confirm-no-rows**).
- No rows and an `emptyMessage` plus an `extraAction`: the message shows with the button under it (MUST; **empty-message**, **extra-action**).
- A row with no `note` and no `detail`: the row shows the box and the label only, and the box has no description (MUST; **row-note-description**).
- A very long label: truncated on one line with an ellipsis and no tooltip; the detail keeps its width (MUST; **row-label-display**, **row-detail**).
- Many rows: the list scrolls inside 20rem; the dialog does not grow (MUST; **list-scroll**).
- Every row checked, or none checked: the confirm hands back every id, or an empty set, and is never disabled for either (MUST; **confirm-nothing-checked**).
- A disabled row: it cannot be toggled and still counts in the confirm set when checked (MUST; **row-disabled**, **confirm-set-disabled-rows**). The dialog does not look at `disabled` when it builds the set.
- A row removed from `rows` while open: the confirm set is built from the current `rows`, so its id is not in the set whatever its toggle was (MUST; **confirm-set**).
- A row's `checked` changed by the host while the reader has not touched it: the box follows the new value (MUST; **toggle-back-follows-row**). Once the reader has toggled it, the reader's value is kept.
- Duplicate row ids: the dialog does not check for them; the rows share one toggle entry, so they change together, and the set holds the id once (SHOULD be avoided; **row-ids-unique**).
- `onConfirm` throws synchronously, rejects, or rejects with a value that is not an `Error`: the dialog stays open, shows the message or `failureMessage`, and can confirm again (MUST; **confirm-failure-stays-open**, **failure-retry**).
- `onConfirm` throws an `Error` whose message is an empty string: the dialog's failure becomes the empty string, which is not null, so the host's `error` is hidden and no line is drawn; the failure is silent (actual behavior; the dialog stays open, MUST per **confirm-failure-stays-open**).
- The host's `error` and a failure of the dialog's own at once: only the dialog's failure shows (MUST; **host-error**).
- `onClose` called after the confirm resolves but the host does not set `open` false: the dialog stays open with its toggles intact, because `open` is the host's (MUST; **confirm-success-closes** is a call, not a close).
- The host sets `open` false while `onConfirm` is still running: the dialog resets as for any close, but the running confirm still settles afterwards, calling `onClose` on success or setting a failure on error. The dialog does not cancel the confirm (actual behavior; hosts SHOULD NOT close the dialog while a confirm runs).
- Escape, ×, Cancel and a click outside while a confirm runs: none closes the dialog (MUST; **busy-no-dismiss**, **outside-click**).
- A click outside the dialog at any time: ignored, by the shared Dialog's pointer-dismissal setting (MUST; **outside-click**).
- A row whose `label` is empty: the box has an empty accessible name; the source does not guard it (actual behavior).

