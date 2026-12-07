
- **Role**: Container holding button and icon
- **Restore button role**: Button (role automatically provided by NSButton)
- **Restore button label**: "Restore Pane" (set via accessibility label and accessibility description)
- **Glyph accessibility description**: Tooltip text if provided; when `tooltip` is empty (the default), falls back to "Minimized Pane"
- **Accessibility IDs**: `pane.restore` for restore button, `pane.minimized.glyph` for glyph view. When `chromeID` is set (a pane sets it to its `paneChromeID`), each is qualified with it in the middle, `pane.<chromeID>.<part>` (`PaneChromeID`), so the panes of one window never share an identifier. The scoped form supersedes the bare names wherever a pane owns the bar: the bare `pane.<part>` survives only as an alias that `dev.py ax find`/`press` and the UI tests' `paneChrome(_:)` resolve to every pane's control of that part. `chromeID` must be the same on every launch of the same pane (`paneChromeID`: the persisted layout node id, else the owner's fixed `paneChromeRole`, else the content's type name slugged), never a per-instance `UUID()`.
- **Click target size**: The strip is 28 points wide, so a 44×44 target — the iOS touch-target minimum — cannot fit in either dimension. The restore button sizes to its own intrinsic content size (`.accessoryBarAction` bezel, image-only, no minimum-size constraint in source); this is a mouse-driven macOS chrome control, not an iOS touch target. See **touch-target-size** in Compliance for a `partial` accounting of the shortfall.
- **Keyboard navigation**: Restore button is keyboard-accessible via Tab (provided by NSButton)

