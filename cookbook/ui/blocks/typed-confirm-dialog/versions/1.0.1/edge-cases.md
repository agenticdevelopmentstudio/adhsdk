
- **Null and empty input**: `confirmValue` of `""` MUST keep the button disabled (vector tcd-006); an empty `title`, `description` or label renders an empty element and has no other effect.
- **Boundary values**: typed text one character short of, or one character beyond, `confirmValue` MUST NOT arm the button (vector tcd-003); the match has no length limit of its own.
- **Whitespace and case**: a space at either end or a different case MUST NOT arm the button (vectors tcd-004, tcd-005).
- **Error with an empty message**: when `onConfirm` throws an `Error` whose `message` is `""`, the failure line renders nothing, because the error line treats an empty message as no error; the dialog still stays open and unlocked. This is source behavior the recipe records, not a requirement to hide the failure.
- **Value changes while open**: if the caller changes `confirmValue` while the dialog is open, the armed rule re-evaluates against the new value at once; the typed text is not cleared.
- **Double activation**: a second press during the run MUST NOT call `onConfirm` again, because the button is disabled and the confirm handler returns unless the button is armed (vector tcd-008).
- **Caller closes while the action runs**: if the caller sets `open` to false mid-action, the typed text, busy state and failure message reset at once, but the pending `onConfirm` is not cancelled; when it resolves the dialog still calls `onClose`, and when it throws it sets a failure message that stays hidden until the next opening resets it. A caller MUST NOT rely on closing the dialog to cancel the action.
- **Failure then typing**: editing the input after a failure does not clear the failure line; it clears only at the next confirm or on close.
- **Concurrent access**: not applicable beyond double activation; the component's state is local to one mounted instance and updated from one UI thread.
- **Offline or disconnected state**: not applicable to the component itself; connectivity is the action's concern, and a network failure reaches the dialog as a thrown value handled by `failure-message-source`.

