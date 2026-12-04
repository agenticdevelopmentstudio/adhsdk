
- **one-size-every-step**: The dialog MUST keep one size across all its steps, 960 by 736 CSS pixels for a hub wizard, capped to the window. It MUST NOT grow or shrink between steps; a tall step scrolls inside the body.
- **one-footer**: Every step MUST use one footer layout: Back at the left; Cancel then the step's action at the right. The action reads "Next" on every step but the last, and names the result on the last ("Create site"). Back MUST NOT show on the first step; the place it would take stays empty, so Cancel and the action do not move.
- **list-only-steps-that-apply**: The dialog MUST show its steps in order (a step list or step indicator), and a step that does not apply to the choices made so far MUST NOT be listed or visited. Example: choosing a template that fixes the layout removes the Arrange step.
- **back-keeps-choices**: Back MUST return to the previous listed step with every choice made so far intact. A choice that removes or restores a later step MUST update the list at once.
- **action-disabled-until-valid**: A step's action MUST be disabled until the step holds what it needs, and its fields MUST say what is missing.
- **create-error-above-footer**: A failed create MUST keep the dialog open on its last step with every choice intact, and MUST show the error in one place, above the footer. The action MUST read its in-progress form ("Creating…") while the create runs, and the dialog MUST NOT be dismissible then.
- **done-step**: A wizard MAY end with a Done step after the create succeeds. Its footer offers Close and an action that opens the new record ("Open site"), which selects it in the stack. Back and Cancel MUST NOT show on it, and closing it MUST NOT raise the guard.
- **guard-part-way**: Closing the dialog part-way (Cancel, Escape, the backdrop, Back in the browser) after the reader has typed or chosen anything MUST raise the shared alert with Discard and Stay, and Stay focused. Before any input it closes at once.
- **create-in-modal**: The stack MUST NOT move while the dialog is open; on success the owning list MUST select the new record, as create-in-modal requires.

