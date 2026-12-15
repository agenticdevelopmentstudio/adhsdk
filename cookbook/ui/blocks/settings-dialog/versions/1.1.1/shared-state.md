
- **Draft**: one object holding every editable setting, seeded from the saved
  settings when the dialog opens and discarded when it closes.
- **Dirty**: the draft differs from the saved settings; drives Save's enabled
  state and the exit guard.
- **Per-section state**: which sections hold changes and which hold errors,
  for the section markers.
- **Saving**: true while the save runs; disables the footer and dismissal.

