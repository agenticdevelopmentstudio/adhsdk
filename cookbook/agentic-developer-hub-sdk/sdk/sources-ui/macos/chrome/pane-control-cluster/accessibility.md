
- **Role/trait**: Container with three buttons, each with button role
- **Accessibility IDs**: Close: "pane.close"; Minimize: "pane.minimize" (or "pane.restore" when minimized); Zoom: "pane.zoom"; Move: "pane.move"; Fit: "pane.fit". When `chromeID` is set (a pane sets it to its `paneChromeID`), each is qualified with it in the middle, `pane.<chromeID>.<part>` (`PaneChromeID`), so the panes of one window never share an identifier. The scoped form supersedes the bare names wherever a pane owns the bar: the bare `pane.<part>` survives only as an alias that `dev.py ax find`/`press` and the UI tests' `paneChrome(_:)` resolve to every pane's control of that part. `chromeID` must be the same on every launch of the same pane (`paneChromeID`: the persisted layout node id, else the owner's fixed `paneChromeRole`, else the content's type name slugged), never a per-instance `UUID()`.
- **Accessibility labels**: Close: "Close Pane"; Minimize: "Minimize Pane" or "Restore Pane"; Zoom: "Zoom Pane" or "Unzoom Pane"
- **Tooltips**: Identical to accessibility labels; displayed on hover
- **Glyph accessibility**: Each button's SF Symbol includes an accessibility description matching its label (e.g., "Close Pane" for the xmark)
- **State announcements**: Minimize button's label and glyph change reflect the state; screen readers announce the change on next access
- **Minimum target size**: macOS (pointer-based, `.accessoryBarAction` bezel): no fixed minimum is enforced; the button matches the compact sizing convention of system window controls. iOS (touch, per the UIKit port in Platform Notes): 44×44pt per Apple HIG.

