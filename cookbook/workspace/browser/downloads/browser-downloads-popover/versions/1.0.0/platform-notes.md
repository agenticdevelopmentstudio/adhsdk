
- **SwiftUI**: Start from `.popover` on the button, with a `VStack` of rows and
  `ProgressView(value:)`. Setting `isPresented` from the button toggles without
  the press matching AppKit needs.
- **AppKit / UIKit**: `BrowserDownloadsPopover` and
  `BrowserDownloadsPopoverRow` in `Downloads/BrowserDownloadsPopover.swift`,
  over a transient `NSPopover`. A transient popover closes on the mouse-down,
  before the button's action, so `BrowserPopoverAnchorToggle` matches the
  closing press by event number. A row's buttons sit in a stack view, whose own
  hugging priority (`setHuggingPriority`, not the content hugging priority)
  keeps the button at the row's right edge.
- **Compose**: A `DropdownMenu` or `Popup` anchored to an `IconButton`, with
  `LinearProgressIndicator`; open files with an `ACTION_VIEW` intent. There is
  no Finder to show a file in, so open the system's downloads list instead.
- **React/Web**: A popover element anchored to a button, with `<progress>`,
  whose missing `value` makes it indeterminate. A page cannot show a file in
  the file manager.
- **WinUI 3**: A `Flyout` on the bar's `Button` (`Placement="Bottom"`), which
  closes on an outside click. Fill it with an `ItemsRepeater` in a
  `StackPanel` of `Width="380"`. Each row is a `Grid` with columns `24,*,Auto`:
  an `Image`, a stack of `TextBlock` (`TextTrimming="CharacterEllipsis"`) and
  `ProgressBar` (`IsIndeterminate` for an unknown size), then a `Button`
  holding a `FontIcon` or "Open". Set `AutomationProperties.Name` on each
  button. Open a file with `Launcher.LaunchFileAsync` and show one with
  `Launcher.LaunchFolderPathAsync` and `ItemsToSelect`.

