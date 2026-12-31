
- **running-rows**: The popover MUST show one row for each running download.
- **running-order**: Running rows MUST come first, in the order the downloads
  started, oldest at the top.
- **running-row-contents**: A running row MUST show the file type's icon, the
  file name, a progress bar, a detail line and a cancel button.
- **determinate-progress**: The progress bar MUST show the fraction received
  when the download's size is known.
- **indeterminate-progress**: The progress bar MUST be indeterminate when the
  size is not known.
- **row-kept-while-running**: A running download MUST keep the same row as its
  bytes arrive.
- **running-detail**: A running row's detail MUST read "<received> of <size> ·
  from <host>".
- **running-detail-unknown-size**: With no known size the detail MUST read
  "<received> · size unknown · from <host>".
- **cancel-one**: A row's cancel button MUST cancel that download and no other.
- **recent-finished-rows**: The popover MUST show one row for each download that
  finished no more than 24 hours ago and whose file is still at its
  destination.
- **recent-order**: Finished rows MUST come after the running rows, the most
  recently finished first.
- **recent-from-history**: Finished rows MUST come from the pane's download
  history, looking at no more than its 100 most recently started entries.
- **no-history-no-finished-rows**: A popover given no history MUST list running
  downloads only.
- **finished-row-contents**: A finished row MUST show the icon, the name and
  "<size> · from <host>", with an Open button and neither a progress bar nor a
  cancel button.
- **trailing-button-position**: The cancel button, or the Open button of a
  finished row, MUST end at the row's right edge.
- **open-finished**: A finished row's Open button MUST open the file in its app.
- **reveal-finished**: A mouse-down on a finished row outside its Open button
  MUST show the file in the Finder, without waiting for the release.
- **leaving-actions-close**: Opening a file, showing one in the Finder and Show
  All Downloads MUST each close the popover.
- **ended-leaves**: A download that ends in any way MUST lose its running row at
  once.
- **finished-returns**: While the popover shows, a download that finishes and is
  recorded in the popover's history MUST get its finished row when that history
  next reports a change.
- **late-start**: A download that starts while the popover shows MUST get a row.
- **no-rows**: With nothing to list, the row area MUST be hidden and Show All
  Downloads MUST still show.
- **show-all**: Show All Downloads MUST call the host's action each time it is
  pressed.
- **show-all-without-host**: While the host has set no action, Show All
  Downloads MUST be disabled.
- **anchor-toggles**: A click on the Downloads button while the popover shows
  MUST close it and not open it again.
- **outside-click-closes**: A click outside the popover MUST close it.
- **stops-when-closed**: Once closed, the popover MUST stop following downloads
  and the history.
