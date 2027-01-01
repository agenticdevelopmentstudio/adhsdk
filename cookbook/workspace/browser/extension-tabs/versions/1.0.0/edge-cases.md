
- **Null and empty input**: A tab answers its web view's title and address:
  one that has loaded nothing has no address, and a blank one has the blank
  page's. A page that declares no language and has no text answers no language.
- **The tab is gone**: Once its engine is released, each request MUST fail
  with "The tab is gone.", and its title and address answer nothing. A closed
  tab whose engine is still held is not detected: a load, an activation or a
  close does nothing and reports success.
- **The pane has no window**: Changing its state, frame or focus MUST fail with
  "The pane has no window."
- **Boundary value**: The closing mark is dropped on the main queue's next turn,
  after the pane has let the tab go.
- **Closing the pane's only tab**: The pane keeps it as a blank tab, so nothing is
  reported closed.
- **Pane discarded**: The window MUST leave the host and forget its tabs.
- **Duplicate and `window.close()`**: A duplicated tab is not marked as opened by
  a script, so its page closes it only by the one-page rule
  (`workspace/browser/page-close`).
- **Concurrent access**: Not applicable: everything runs on the main actor.
- **Offline**: Not applicable: the adapters use no network; a load that fails is
  the engine's to report.

