
- **SwiftUI**: No view is involved. Keep the rule in the model that owns the
  tabs and store the value with each tab's `Codable` entry.
- **AppKit / UIKit**: `WebBrowserPaneViewController` in
  `WebBrowserPaneViewController.swift` holds the rule (`pageMayClose`), the
  request (`browserEngineDidRequestClose`) and the stored entry
  (`StoredBrowserTab`). `recordHistory` stores a tab as soon as it first counts as
  navigated; the engines report history changes through
  `browserEngineHistoryDidChange`. Every load the pane tells a tab to make goes through
  `startLoad`, which keeps it as `BrowserTab.requestedURL` until it commits or
  ends; `BrowserTab.committedURL` is what its engine has shown. WebKit reports a
  download's start and later asks where to save it, and Chromium only asks, so
  `navigationBecameDownload` runs on the one's start and the other's question.
  `isAnotherPage(_:)` compares an address
  with `BrowserTab.heldURL`: the commit asks it of the request and of what came,
  the stored entry of the address it stores. The end
  of a load is read from the engine's `loadingChanges`, because WebKit reports a
  stopped one to nobody else. `WKWebView.url` names a load's address, and each
  redirect's, before it commits, and goes back to the page shown when the load
  ends without one. WebKit's `webViewDidClose` only stops a
  page, which stays usable; Chromium has already destroyed its browser
  (`isClosedByPage`).
- **Compose**: Android's `WebView` reports the request through
  `WebChromeClient.onCloseWindow`; read `canGoBack` and `canGoForward`, and keep
  the value with the saved tab.
- **React/Web**: A web app cannot host another site's top-level page this way.
  An embedded frame's `window.close()` does nothing, so there is no rule to
  port.
- **WinUI 3**: `WebView2` raises `CoreWebView2.WindowCloseRequested`. Handle it
  by reading `CanGoBack` and `CanGoForward`, mark tabs made from
  `NewWindowRequested` as opened by a page, and remove the `TabViewItem` only
  when the rule allows it. Keep the value in the saved session, since a new
  `WebView2` starts with an empty history.

