
- **SwiftUI**: No view is involved; the adapters are the same behind a
  `WebView`.
- **AppKit / UIKit**: `SafariExtensionWindow` (`WKWebExtensionWindow`,
  `BrowserPaneTabObserver`) and `SafariExtensionTab` (`WKWebExtensionTab`) in
  `SafariExtensions/SafariExtensionAdapters.swift`. Never name a tab after
  `didCloseTab`: WebKit logs that it does not contain the active tab. `loadURL`
  goes to `WebBrowserPaneViewController.load(_:inTab:)`, never to the engine.
- **Compose**: Android's `WebView` runs no web extensions. GeckoView does, with
  `WebExtension.TabDelegate` on each `GeckoSession`.
- **React/Web**: Not portable: a web page cannot host extensions.
- **WinUI 3**: `CoreWebView2Profile.AddBrowserExtensionAsync` installs
  extensions, but WebView2 gives the host no tab or window adapter, so there is
  nothing to answer through.

