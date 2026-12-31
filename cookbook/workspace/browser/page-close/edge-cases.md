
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
- **A pane whose store keeps nothing**: A web browser window's tabs are not
  restored, so only the rule within one launch applies.
- **Concurrent access**: Not applicable: tabs and engines are used on the main
  actor alone.
- **Offline**: Not applicable: the rule reads no network state.

