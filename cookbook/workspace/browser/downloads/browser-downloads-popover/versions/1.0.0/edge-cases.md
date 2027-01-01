
- **Null and empty input**: A download with no source host MUST leave "from
  <host>" out of its detail. One with no file extension, or one the system does
  not know, MUST show the generic document icon.
- **Announced size of zero**: The detail MUST read as an unknown size.
- **Boundary value**: A download that finished exactly 24 hours ago is still
  listed.
- **A finished file deleted while the popover shows**: Its row stays until the
  history is next read; opening it hands the system a missing file.
- **History cannot be read**: The error MUST be logged, and the finished rows
  stay as last read. The popover shows no message.
- **Finished rows age out**: The 24 hours are checked when the history is read,
  not on a timer, so a row can outstay them while the popover stays open.
- **A download both running and in the recent list**: It MUST have one row, the
  running one.
- **Many rows**: The rows do not scroll; the popover grows with them.
- **A press on the button released elsewhere**: The press closes the popover,
  and the next click on the button MUST open it.
- **A history change during the first read**: The popover starts listening for
  changes once its first read has returned, so a change in between shows only at
  the next change or the next opening.
- **Closed during a history read**: That read still finishes and updates the
  closed popover's rows once; nothing after it does.
- **A different history given to the pane**: The pane keeps one popover while
  its Downloads button shows, and that popover reads the history it was made
  with.
- **Concurrent access**: The popover, the manager and the rows are used on the
  main actor alone; only the history reads are asynchronous, as above.
- **Offline**: The popover uses no network. A download that loses its connection
  ends through the download manager and leaves.

