
- **Closing during a save**: impossible by design (save-writes-the-draft); a
  route change while saving waits for the save to settle, then applies the
  exit guard to whatever remains.
- **The record changes underneath**: if the record is updated elsewhere while
  the dialog is open, the draft keeps the reader's edits; the save sends the
  draft, and a conflict comes back as a save error.
- **A Danger zone action succeeds**: archiving or deleting the record closes
  the dialog and drops any draft without the exit guard, because the record
  the draft belongs to is gone from view.
- **A small window**: the dialog is capped to the window; the section list
  keeps its width and the body narrows, its content wrapping rather than
  scrolling sideways; below that, the dialog is a sheet (one-fixed-size).

