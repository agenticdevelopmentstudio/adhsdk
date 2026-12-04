
- **React/Web**: `RecordSettingsDialog` in
  `packages/web/packages/ui/src/blocks/record-settings-dialog.tsx`, exported as
  `@adh-sdk/ui/blocks/record-settings-dialog` (named so because shipr already
  exports a `SettingsDialog` of its own). Built on the shared `Dialog` with the
  fixed size, header help control and footer error line from `dialog-chrome.tsx`,
  the shared `UnsavedChangesAlert` for the exit guard and `Button` for the
  footer. Pointer dismissal on the backdrop, Escape and the close control all
  route through the guard; nothing dismisses while `busy`. Below `sm` the dialog
  is a sheet and the section list wraps above the body. First host:
  `SiteSettingsDialog` in adh-sites.
- **SwiftUI**: A `.sheet` with a fixed `frame`, a `NavigationSplitView`-style
  list on the left, and `.interactiveDismissDisabled()` while dirty, with a
  confirmation dialog for the guard.
- **Compose**: A `Dialog` with fixed size, a `Row` of a section list and the
  section body, and `BackHandler` routing Back through the guard.
- **AppKit / UIKit**: A window-modal sheet with a source-list table on the
  left; on iOS a form sheet with a sidebar-style list.
- **WinUI 3**: A `ContentDialog` cannot host a second dialog, so the guard is
  an in-dialog overlay; the section list is a `ListView`.

