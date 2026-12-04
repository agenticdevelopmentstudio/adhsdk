
- **Decision**: A multi-step dialog is its own recipe beside
  CreateResourceDialog, not a mode of it.
  **Rationale**: CreateResourceDialog is one form with a guarded close; a
  wizard adds steps, step lists and Back. Keeping them apart keeps the single
  form simple and gives every wizard one rule to build to.
  **Approved**: pending
- **Decision**: One size and one footer for every step.
  **Rationale**: A dialog that resizes per step moved its buttons under the
  reader's pointer; one footer means Cancel and the action are always where
  they were.
  **Approved**: yes
- **Decision**: A step that does not apply is not listed.
  **Rationale**: A greyed or skipped step tells the reader about a choice
  they did not make; the list should be the path they will actually walk.
  **Approved**: yes

