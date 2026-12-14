
- **React/Web**: `MultiStepDialog` in
  `packages/web/packages/ui/src/blocks/multi-step-dialog.tsx`, exported as
  `@adh-sdk/ui/blocks/multi-step-dialog`. Takes an optional `size` (`fixed`, the
  default, or `large`), chosen from `FIXED_DIALOG_SIZES` in `dialog-chrome.tsx`.
  Built on the shared `Dialog` with the
  size, header help control and footer error line from `dialog-chrome.tsx`
  and the shared `StepTrack`; the footer is one component shared by every step,
  and the Done step swaps Back and Cancel for Close. Escape, the close control
  and the backdrop route through the guard; nothing dismisses while `busy`.
  First host: `NewSiteWizard` in adh-sites.
- **SwiftUI**: A `.sheet` with a fixed frame and a single toolbar whose
  buttons change their titles, not their places.
- **Compose**: A `Dialog` holding one `Scaffold`-like column with a fixed
  footer row.
- **AppKit / UIKit**: A sheet with a fixed content size; the footer is one
  view reused across steps.
- **WinUI 3**: A `ContentDialog` with custom content; its built-in buttons
  serve as Cancel and the action, and Back is a button in the content's
  footer area at the left.

