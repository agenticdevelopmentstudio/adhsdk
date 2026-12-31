
- **Request from an engine in no tab**: It MUST be ignored; nothing closes and
  nothing is logged.
- **Null and empty input**: A tab stored with no address is restored blank,
  except the front one, which loads the pane's stored address or else the Home
  Page; its navigated value is read the same way. A refused tab with no address
  to go back to MUST be revived on the blank page.
- **Boundary value**: One page is the most a tab can have held and still be
  closed by it; the second page makes it navigated.
- **Unreadable list**: A stored list that cannot be decoded is taken as no list.
  The pane MUST then restore one tab, navigated if an address was stored.
- **Older build reading a newer list**: The added value is one more key in each
  entry, which a build that does not know it MUST be able to skip
  (`testAnOlderBuildStillReadsTheNewTabList`).
- **A one-page tab from an old list**: Its page is refused after the update and
  the person closes it by hand.
- **A last tab closed by the person on an engine that keeps its history**: The
  engine is reused, so if it still reports back history the blank tab counts as
  navigated again.
- **Two spellings of one address**: Addresses that differ only in the case of
  the scheme or host, or in a missing `/` path, MUST count as the same page.
- **A restored address that never loaded**: The store does not say whether a
  tab's address ever committed, so a restored one counts as held.
- **A rebuild during a redirect of the held page**: Accepted: the pane cannot
  tell the redirect from a link the person followed, so the tab counts as
  navigated once the redirect's page commits, and that page is refused
  (`testARebuildDuringARedirectOfTheTabsPageIsRefused`). Refusing is the safe
  side.
- **A page that replaces its own address while still loading**: Accepted: until
  the load ends, the new address cannot be told from a page the tab is on its way
  to. A tab rebuilt before then, or stored then and not again before a relaunch,
  counts as navigated. Refusing is the safe side.
- **The app quits during a redirect of the held page**: Accepted: the tab may be
  stored on the redirect's address, which cannot be told from a link the person
  followed, so it counts as navigated after the relaunch. Refusing is the safe
  side.
- **An address typed in an engine's own toolbar**: Before the tab's page has
  committed, the pane cannot tell it from a redirect of that page, so it counts
  only by the engine's own history.
- **A pane whose store keeps nothing**: A web browser window's tabs are not
  restored, so only the rule within one launch applies.
- **Concurrent access**: Not applicable: tabs and engines are used on the main
  actor alone.
- **Offline**: The page a restored tab holds fails to load and stays the page it
  holds, so going to another one through the pane makes the tab navigated once it
  commits.

