
**Decision**: The dialog keeps the reader's toggles itself, as a map holding an entry only where the choice differs from the row's `checked`, and the host reads back only the checked ids.
**Rationale**: The host hands over the state it has and gets one answer, so it never mirrors toggles. Holding only differences means a row the host adds while the dialog is open, and a row the reader has toggled back, both follow the host's `checked`. The first consumer's "Add a file list" depends on that.
**Approved**: pending

**Decision**: Closing the dialog forgets the toggles, the busy state and the failure, and this is done while rendering the change of `open`, not in an effect.
**Rationale**: Each opening then starts from the rows. Adjusting during render avoids a frame in which the stale toggles show, as the source comment on the pattern says ("never synced in an effect after it").
**Approved**: pending

**Decision**: While `onConfirm` runs, nothing dismisses the dialog: the buttons and the list are disabled, the × is hidden, and Escape does nothing.
**Rationale**: A dismissal mid-action would leave the host unsure whether the choice was sent. The source comment says "never dismiss mid-action". The list is held with `BusyLock`, which is both disabled and inert so that the custom checkbox, which `:disabled` does not reach, is also locked.
**Approved**: pending

**Decision**: A failure of `onConfirm` stays inside the dialog, above the buttons, and the dialog stays open with the toggles as they were.
**Rationale**: The reader can retry without choosing again, and sees the reason next to the buttons rather than behind a closed dialog.
**Approved**: pending

**Decision**: The whole row is a `label` for the checkbox, and the checkbox is named by `aria-labelledby` the label text alone, with the note as its description.
**Rationale**: A click on the words toggles the box, which makes a larger target than the 16px box, and a screen reader reads the label as the name and the note as supporting text rather than one long name. This is a source choice; the open question on `target-size` still stands.
**Approved**: pending

**Decision**: A disabled row still counts in the confirm set when it is checked, and the confirm button stays enabled with nothing checked.
**Rationale**: The source builds the set from each row's checked state and never reads `disabled` there, and it never disables the confirm for an empty choice. The dialog treats an empty choice as an answer like any other. A host that wants a minimum must check the set itself and throw from `onConfirm`.
**Approved**: pending

**Decision**: Row ids SHOULD be unique, and the dialog does not check them.
**Rationale**: The source comment calls the id "Unique in the list" and keys both rows and toggles by it. Rows with one id share one toggle and appear once in the set. Checking at runtime was not built, and a host that cannot guarantee unique ids can derive one.
**Approved**: pending

**Decision**: An `Error` with an empty message produces a silent failure, and a host's `error` is hidden by any failure of the dialog's own, including that one.
**Rationale**: The source takes `e.message` as is and combines the two errors with `??`, which treats an empty string as a value. This is recorded as the actual behavior, not as a recommendation. A host whose confirm can throw an empty message should throw a message instead.
**Approved**: pending

**Decision**: A confirm that settles after the host has closed the dialog still calls `onClose` or sets a failure.
**Rationale**: The source resets state on the change of `open`, but the pending confirm is not cancelled and runs its settle code. The dialog gives the reader no way to close it mid-confirm, so only a host can.
**Approved**: pending

**Decision**: "Cancel" is a literal in the block, the failure default is the literal "Something went wrong.", and the confirm labels come from the host.
**Rationale**: The host names its action ("Save", "Upload") because the dialog does not know the action; the fixed words were not moved to a translation layer. The source has no translation call, so the compliance row for hardcoded strings is failed.
**Approved**: pending

**Decision**: The list is capped at 20rem and the dialog at 32rem, and a host may widen the dialog through `className`.
**Rationale**: The rows are short lines with an ellipsis, so a narrow dialog fits them; a long list scrolls in place so the dialog's footer stays on screen.
**Approved**: pending

