
- **No Window menu**: The menu goes directly before the menu whose submenu is
  titled Help, else at the end of the bar.
- **Menu moved by the host**: When the bar is rearranged and the menu is no
  longer directly before Window, the next presence update moves it back; when
  it sits in another menu, it is taken out of that menu first.
- **Install called again**: A second `install(in:)` drops the earlier
  subscriptions and follows the new bar alone.
- **Empty tab in front**: An `about:` address is not a page; Open Page With's
  list is cleared and the page items are disabled.
- **The front page changes**: Open Page With's list is rebuilt for the new
  address on the next refresh, and only then.
- **Page gone before the action**: Choosing an Open Page With app or Show Page
  Source when the front tab no longer shows a page does nothing.
- **Legacy encoding**: A main resource whose recorded encoding is unknown or
  fails to decode is read as UTF-8, then as Latin-1, which decodes any bytes.
- **Two sources of one host**: Each is written to its own UUID folder, so
  neither overwrites the other.
- **page-source-failure**: NEEDS REVIEW: Not implemented in source. When the web archive cannot be made, read or decoded, or the file cannot be written, Show Page Source only logs an error and opens nothing; the person sees no message. Settling it needs a decision on whether a failure is shown (an alert, or a tab with the reason).
- **open-page-with-failure**: NEEDS REVIEW: Not implemented in source. When the system fails to open the page in the chosen app, the failure is only logged; the person sees no message. Settling it needs the same decision as the open question on `page-source-failure`.
- **Inspector disappears**: When WebKit stops answering `_inspector` or the
  inspector stops answering `show` or `showConsole`, the items are disabled on
  the next refresh and a perform sends nothing and logs "unavailable".
- **Front tab in the default store**: Empty Caches empties the default store
  once; it adds the front tab's store only when that is a different object.
- **Offline or disconnected state**: Not applicable: every action is local to
  the machine.

