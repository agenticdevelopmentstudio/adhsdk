
| ID | Requirements | Input | Expected |
|---|---|---|---|
| sd-001 | one-fixed-size | open the dialog, move through every section | the dialog's size never changes; a tall section scrolls inside the body |
| sd-002 | footer-cancel-then-save, save-disabled-when-pristine | open the dialog | the footer shows Cancel then Save at the right; Save is disabled; the header's × ("Close") is the only other close control, and it closes the pristine dialog at once |
| sd-003 | one-draft, section-markers | change a field in General, move to Access, change a field | both changes are kept; General and Access each carry a dot; Save is enabled |
| sd-004 | save-writes-the-draft | press Save | Save reads "Saving…", both buttons are disabled, the section's fields take no input, Escape and the backdrop do nothing; on success the dialog closes and the detail shows the new values |
| sd-005 | save-error-above-footer | Save fails on a field in Access | the dialog stays open with the draft; the error shows above the footer; Access carries a red dot |
| sd-006 | guard-every-exit | with changes, press Cancel; then ×; then Escape; then the backdrop; then browser Back | each raises "Discard unsaved changes?" with Stay focused; Stay keeps the draft; Discard closes |
| sd-007 | guard-every-exit | with no changes, press Cancel | the dialog closes at once, no alert |
| sd-008 | danger-zone-last | open the Danger zone and choose Archive… | a confirmation opens; on confirm the record is archived at once, without Save |
| sd-009 | open-over-the-record | open and close the dialog | the record stays visible behind it; the breadcrumb and selection do not change |
| sd-010 | section-list | open the dialog naming Layout; then open it naming nothing | it opens on Layout; then on the first section |
| sd-011 | one-fixed-size | narrow the window to a phone's width | nothing scrolls sideways; the dialog is a sheet with the section list above the body |

