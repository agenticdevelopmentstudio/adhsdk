
- **React/Web**: Built on the shared `Dialog` with a fixed-size content box,
  the shared `UnsavedChangesAlert` for the exit guard and `Button` for the
  footer. Pointer dismissal on the backdrop routes through the guard.
- **SwiftUI**: A `.sheet` with a fixed `frame`, a `NavigationSplitView`-style
  list on the left, and `.interactiveDismissDisabled()` while dirty, with a
  confirmation dialog for the guard.
- **Compose**: A `Dialog` with fixed size, a `Row` of a section list and the
  section body, and `BackHandler` routing Back through the guard.
- **AppKit / UIKit**: A window-modal sheet with a source-list table on the
  left; on iOS a form sheet with a sidebar-style list.
- **WinUI 3**: A `ContentDialog` cannot host a second dialog, so the guard is
  an in-dialog overlay; the section list is a `ListView`.

