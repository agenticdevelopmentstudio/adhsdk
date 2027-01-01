
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| downloads-popover-001 | running-rows, running-order, running-row-contents, cancel-label, trailing-button-position | Two downloads start, then the popover opens (`testOneRowPerRunningDownload`) | Rows one.zip, two.dmg; the first's button is labelled "Cancel download of one.zip" and ends at the row's right edge |
| downloads-popover-002 | determinate-progress, row-kept-while-running, running-detail | 40 of 100 bytes arrive, then 30 more (`testTheProgressBarAdvances`) | The bar goes 0, 0.4, 0.7 on the same row; the detail ends "from example.com" |
| downloads-popover-003 | indeterminate-progress, running-detail-unknown-size | A download with no announced size (`testAnUnknownSizeIsIndeterminate`) | An indeterminate bar; the detail holds "size unknown" |
| downloads-popover-004 | cancel-one, ended-leaves | Cancel the first of two (`testCancelLeavesThePopoverAndIsRecordedCanceled`) | Only the second row is left, still running; the first is recorded canceled |
| downloads-popover-005 | ended-leaves, no-history-no-finished-rows | With no history given, one download finishes and one fails (`testFinishedAndFailedDownloadsLeave`) | Each row leaves as it ends |
| downloads-popover-006 | recent-finished-rows, recent-order | Entries finished 1, 2, 24 and 25 hours ago, one finished with its file gone, one canceled (`testRecentFinishedKeepsADaysFilesNewestFirst`) | The 1-hour entry, the 2-hour one, then the 24-hour one |
| downloads-popover-007 | recent-from-history, finished-returns | With a history and the popover showing, a download finishes and the history records it | Its running row leaves, then a finished row shows |
| downloads-popover-008 | finished-row-contents, trailing-button-position, open-label | A row shows a finished entry (`testAFinishedRowsOpenButtonIsAtTheRightEnd`) | Open shows and ends at the row's right edge; the cancel button is hidden (the hidden bar and Open's label are from the source; the test asserts neither) |
| downloads-popover-009 | open-finished, leaving-actions-close | Press a finished row's Open button | The file opens in its app; the popover closes |
| downloads-popover-010 | reveal-finished, reveal-press, leaving-actions-close | Click a finished row's name, and in a second run press the row through accessibility | The file is selected in the Finder; the popover closes |
| downloads-popover-011 | late-start | A download starts while the popover shows (`testADownloadThatStartsWhileOpenGetsARow`) | A row late.zip appears |
| downloads-popover-012 | no-rows | Open with nothing running and no history (`testThePopoverWithNothingRunning`) | No rows, the row area hidden, Show All Downloads showing |
| downloads-popover-013 | show-all, show-all-without-host | Press Show All Downloads with no host action, then twice with one (`testShowAllDownloadsCallsTheHostsHook`) | Disabled and nothing happens; then enabled and called twice |
| downloads-popover-014 | anchor-toggles | Press the Downloads button three times (`testTheButtonTogglesThePopover`) | Open, closed, open with the current rows |
| downloads-popover-015 | outside-click-closes, stops-when-closed | Click the page while the popover shows, then start a download | The popover closes and its rows do not change |
| downloads-popover-016 | popover-identity, row-identity | Read the content's and a row's accessibility (`testThePopoversIdentifier` covers the content's identifier and that it is an element) | A group identified `browser-downloads.popover`; a row labelled with its file name (no test reads the role or the row) |

