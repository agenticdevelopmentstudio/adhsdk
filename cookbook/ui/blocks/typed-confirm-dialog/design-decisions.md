
- **Decision**: The match is exact, case-sensitive and untrimmed, and an empty `confirmValue` never arms the button.
  **Rationale**: The point of typing the identifier is that the reader read it; a loose match (case-insensitive, trimmed) lets a near-miss delete the wrong record. An empty value would otherwise equal the empty input and arm the button with nothing typed, so the source guards it explicitly.
  **Approved**: pending
- **Decision**: The dialog runs `onConfirm` itself and owns `busy` and the failure line, where the category delete dialog leaves both to the host.
  **Rationale**: Every caller wants the same lock and the same in-dialog failure, so the dialog holds them once. A caller that must drive busy and error from outside needs a different component.
  **Approved**: pending
- **Decision**: While the action runs nothing can dismiss the dialog: both buttons disable, the × is hidden, and Escape is ignored.
  **Rationale**: A delete that has started cannot be abandoned from the UI, and closing would hide the outcome; the failure appears inside the dialog so it cannot be missed.
  **Approved**: pending
- **Decision**: A thrown value that is not an `Error` shows the caller's `failureMessage`; an `Error` shows its own message, even when empty.
  **Rationale**: The caller knows the right words for an unknown failure; an `Error` message is usually the more specific reason. The empty-message case falls out of the error line's truthy guard and is recorded as a quirk, not endorsed.
  **Approved**: pending
- **Decision**: The failure line is a `p` placed in the body, not inside the dialog description.
  **Rationale**: The shared description is itself a paragraph, so a second paragraph would be moved out of it by the browser; the body placement keeps the alert role on the line that appears.
  **Approved**: pending
- **Decision**: Enter in the input does not confirm.
  **Rationale**: The input is not inside a form, so Enter does nothing; for a destructive action the deliberate click on the confirm button is the only way to run it.
  **Approved**: pending
- **Decision**: Cancel's text is fixed English, unlike the confirm and busy labels, which the caller passes.
  **Rationale**: The source gives no reason; it is recorded as the open question on `cancel-label` rather than defended.
  **Approved**: pending

