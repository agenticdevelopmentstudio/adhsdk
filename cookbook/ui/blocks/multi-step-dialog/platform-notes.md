
- **React/Web**: Built on the shared `Dialog` with a fixed-size content box;
  the footer is one component shared by every step.
- **SwiftUI**: A `.sheet` with a fixed frame and a single toolbar whose
  buttons change their titles, not their places.
- **Compose**: A `Dialog` holding one `Scaffold`-like column with a fixed
  footer row.
- **AppKit / UIKit**: A sheet with a fixed content size; the footer is one
  view reused across steps.
- **WinUI 3**: A `ContentDialog` with custom content; its built-in buttons
  serve as Cancel and the action, and Back is a button in the content's
  footer area at the left.

