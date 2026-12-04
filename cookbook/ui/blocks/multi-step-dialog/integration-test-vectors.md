
| ID | Requirements | Input | Expected |
|---|---|---|---|
| msd-001 | one-size-every-step | walk every step | the dialog's size never changes |
| msd-002 | one-footer | open the dialog; move to step 2; reach the last step | step 1 shows Cancel and Next at the right and nothing at the left; step 2 adds Back at the left; the last step's action reads "Create site"; Cancel and the action never move |
| msd-003 | list-only-steps-that-apply | choose a template that fixes the layout | the Arrange step disappears from the step list and Next skips it; choosing a template that leaves the layout open (in Sites, only Custom) restores it, and choosing another fixed one does not |
| msd-004 | back-keeps-choices | fill Details, go Back twice, then Next twice | every choice is still there |
| msd-005 | create-error-above-footer | the create fails | the dialog stays on the last step with its choices; the error shows above the footer |
| msd-006 | done-step, create-in-modal | the create succeeds; press Open site | the dialog closes and the new record is selected in the list |
| msd-007 | guard-part-way | type a name, press Cancel | "Discard unsaved changes?" opens with Stay focused |
| msd-008 | guard-part-way | open the dialog and press Cancel at once | it closes with no alert |
| msd-009 | create-error-above-footer | press Create site and try to type in the step while it runs | the action reads "Creating…", Back, Cancel and the action are disabled, and the fields take no input |
