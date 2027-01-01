
- **page-opened-tab-closes**: A page MUST be able to close a tab that a page
  opened as its popup, whatever the tab's history.
- **script-opened-tab-closes**: A page MUST be able to close a tab that a web
  extension opened (`tabs.create`, `windows.create`), whatever the tab's
  history.
- **one-page-tab-closes**: A page MUST be able to close a tab that holds, and
  has always held, the one page, whoever opened it.
- **navigated-tab-refused**: A page MUST NOT be able to close any other tab: one
  that has been through more than one page and that no page or script opened.
- **history-counts-both-ways**: A tab MUST count as navigated while its engine
  can go back or can go forward.
- **history-survives-engine-swap**: A tab that counted as navigated MUST still
  count so after it gets a new engine, whose own history starts empty.
- **extension-page-swap-counts**: A tab showing a page other than the blank one
  MUST count as navigated once it swaps engines to go to or from a web
  extension's page.
- **replaced-page-counts**: A tab that holds a page and is told to load another
  one MUST count as navigated once that other page commits, even when its
  engine never showed the page it held.
- **held-page**: The page a tab holds MUST be the last one it committed or
  changed its own address to, else the one it was restored with, and MUST carry
  over to a new engine. A blank page is none, and the tab kept blank holds none.
- **own-page-is-not-another**: Loading the page a tab holds, a retry of it
  after a failure, a redirect of that load, and that page loading again after
  another address failed MUST NOT make the tab count as navigated.
- **ended-load-is-forgotten**: A load that ends without committing, because it
  failed, was refused or was stopped, while the engine still shows a page MUST
  NOT affect what counts afterwards. The tab holds the page shown, at the address
  that page has by then given itself, and MUST be stored so when the load ends.
- **uncommitted-address-is-not-held**: An address that never commits, because it
  failed, was replaced or became a download, MUST NOT count as a page the tab
  held.
- **download-keeps-held-page**: When a load becomes a download in a tab whose
  engine has shown no page, the tab MUST go back to the page it holds: it is
  stored on it, and a relaunch or a rebuild loads it. When the held page's own
  address is the download, the tab MUST be stored with no address and as
  navigated, and the pane's stored address MUST go too when the tab is in front,
  so that a relaunch does not fetch the file again.
- **download-keeps-shown-page**: When a load becomes a download in a tab whose
  engine has shown a page, the tab MUST stay on that page and MUST NOT count as
  navigated because of it, even when the page's own address is the download.
- **download-taken-once**: A download MUST be taken as the end of the tab's load
  once, when the engine first tells of it, so a load the tab is given after that
  is not mistaken for it. A tab that went back to the page it holds and is given
  no load after that MUST still count as navigated if another page commits.
- **every-load-counts**: The address bar, the host, a script, a web extension
  and the agent MUST all load through the one place this rule is applied.
- **leaving-stored**: A tab whose stored address differs from the page it holds
  MUST be stored as navigated, whatever it was told to load. Once its load is
  done, the page it came to is the one it holds, so a redirected page or one that
  replaced its own address MUST then be stored as not navigated.
- **history-stored**: Each tab in the stored tab list MUST carry whether it
  counts as navigated.
- **history-survives-relaunch**: A tab stored as navigated MUST count as
  navigated when it is restored.
- **one-page-tab-closes-after-relaunch**: A tab stored as not navigated MUST be
  restored as not navigated, so its one page can still close it.
- **history-stored-at-once**: The stored list MUST be written when a tab, in
  front or behind, first counts as navigated, without waiting for another save.
- **unknown-history-refused**: A restored tab whose stored entry does not say
  whether it was navigated MUST count as navigated.
- **unknown-pane-history-refused**: The tab of a pane that stored an address but
  no tab list MUST count as navigated.
- **old-list-readable**: A tab list stored without the navigated value MUST
  still restore every tab in it.
- **opener-forgotten-on-rebuild**: A tab whose engine is rebuilt by a settings
  or storage change MUST stop counting as opened by a page or a script.
- **opener-not-stored**: A restored tab MUST NOT count as opened by a page or a
  script.
- **last-tab-blank**: When the pane's only tab closes, by its page or by the
  person, the pane MUST keep it as a blank tab.
- **last-tab-starts-over**: The tab kept blank MUST drop its opened-by-a-page or
  opened-by-a-script state and its remembered history. It counts as navigated
  again only by what its engine's own history reports.
- **closed-page-replaces-engine**: When a page closes the pane's only tab, the
  blank tab MUST have a new engine.
- **opener-comes-forward**: When a popup in front closes, the tab whose page
  opened it MUST come forward if it is still open.
- **refused-page-stays**: A refused page whose engine is still usable MUST stay
  as it was, on the same engine.
- **refused-page-revived**: A refused page whose engine is already destroyed
  MUST be replaced by a new engine loading the address the tab showed.
- **outcome-logged**: Each request MUST be recorded in the pane's event log as
  `close` or `close-refused`, with the page's host.

