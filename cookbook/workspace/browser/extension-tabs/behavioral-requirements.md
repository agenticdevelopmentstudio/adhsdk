
- **pane-is-a-window**: Each Safari pane on a profile that runs extensions MUST
  appear to them as one window of the normal type.
- **tabs-in-bar-order**: The window's tabs MUST be the pane's tabs, in bar order.
- **one-adapter-per-engine**: A tab MUST keep the same adapter for as long as it
  keeps its engine.
- **webkit-tabs-only**: A tab whose engine is not WebKit's MUST NOT be listed.
- **closing-tab-unnamed**: A tab that is closing MUST NOT be named in any answer
  once WebKit has been told it closed.
- **active-tab-listed**: The active tab MUST be the pane's tab in front when that
  tab is listed, and none otherwise.
- **private-window-hidden**: A private pane's window MUST count as visible only
  to an extension allowed in private browsing.
- **opened-reported**: Adding a tab to the pane MUST be reported as a tab opened.
- **closed-reported**: Closing a tab MUST be reported as a tab closed, with its
  window staying open.
- **activated-reported**: Bringing a tab forward MUST be reported as activated
  and selected, and the tab it replaced, while still listed, as deselected.
- **replaced-reported**: A tab that gets a new engine MUST be reported as the old
  tab replaced by the new one.
- **changes-reported**: A change of a tab's page MUST be reported as a change of
  its title, address and loading state.
- **host-change-rebuilds**: A new engine on another profile, or across private
  browsing, MUST ask for the window to be made again and report nothing else.
- **pending-address**: A tab waiting to load its page, or told to load one while
  its engine has no page yet, MUST report that page as its pending address.
- **load-through-the-pane**: Sending a tab to an address MUST load it through the
  pane, as a load the tab was told to make.
- **load-replaces-pending**: A load into a waiting tab MUST start at once and
  replace the page the tab waited for.
- **navigation**: An extension MUST be able to reload a tab, with or without the
  cache, and to go back and forward in it.
- **activate-tab**: Activating or selecting a tab MUST bring it forward.
- **deselect-ignored**: Deselecting a tab MUST change nothing and report success.
- **duplicate-tab**: Duplicating a tab MUST open the address its engine shows, a
  blank page when it shows none, in a new tab after the front one, and behind it
  unless the extension asks for it active.
- **close-tab**: An extension MUST be able to close a tab, as its close button
  does.
- **window-not-closable**: An extension's request to close the window MUST be
  refused with "This window cannot be closed by an extension."
- **window-state**: An extension MUST be able to minimize, zoom and enter full
  screen with the pane's window, to restore it from minimized or full screen (a
  zoomed window stays zoomed), and to set its frame.
- **focus-window**: Focusing the window MUST bring it to the front as the key
  window.
- **zoom**: An extension MUST be able to read and set a tab's page zoom.
- **language**: A tab's language MUST be the one its page declares, else the one
  detected from the first 4,000 characters of its text.
- **gesture-grants-page**: A click on an extension's button MUST grant it the
  page in front.
- **commands-reach-host**: A tab's page MUST offer its key events to the
  extensions' shortcuts, and its context menu MUST hold the extensions' items.

