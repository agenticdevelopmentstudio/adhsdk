
- **SwiftUI**: A `CommandMenu("Developer")` inside the scene's `.commands`,
  inserted with `CommandGroup` placement before the window commands and shown
  only while an `@AppStorage("browser.web_inspector_enabled")` value is true;
  `Menu` for the submenus, `Picker` with `.inline` style for User Agent's
  checkmark, `.keyboardShortcut` for Safari's shortcuts and `.disabled(true)`
  for the deferred items. The inspector route stays the AppKit selector check.
- **Compose**: Compose for Desktop's `MenuBar` with a `Menu("Developer")`
  emitted conditionally from the Developer Mode state, `Item` with
  `KeyShortcut` for the shortcuts, `RadioButtonItem` for User Agent and
  `enabled = false` for the deferred items; the embedded browser's own
  devtools call replaces the WebKit inspector.
- **React/Web**: A web app cannot add a native menu bar menu; in an Electron
  shell, a `Menu` template item inserted before the `windowMenu` role while
  the setting is on, `accelerator` strings for the shortcuts,
  `type: 'radio'` items for User Agent, `webContents.openDevTools()` for the
  inspector items and `session.clearCache()` for Empty Caches.
- **AppKit / UIKit**: AppKit: `BrowserDeveloperMenu.swift` builds an
  `NSMenu` with `autoenablesItems = false` and an `NSMenuDelegate`
  (`menuNeedsUpdate`, `menuWillOpen`), inserted into `NSApp.mainMenu` and refreshed on
  `NSApplication.didUpdateNotification`; Open Page With's browsers are
  `NSWorkspace.urlsForApplications(toOpen:)` for `https://example.com/`
  intersected with `urlsForApplications(toOpen: .html)` and filtered by each
  bundle's `CFBundleURLTypes` (`BrowserDeveloperMenu.webBrowsers`,
  `claimsWebLinks`), asked when the menu is inserted and in the Developer
  menu's `menuWillOpen`
  (never from `menuNeedsUpdate`, which also runs on key-equivalent searches),
  which rebuilds the closed submenu and updates the Open Page With item's
  enabled state;
  `BrowserWebInspector.swift` checks
  `responds(to:)` before sending `show`/`showConsole` to `_WKInspector`, and
  `turnOffDeveloperExtras(of:)` is called from
  `WebKitBrowserEngine.applyLiveSettings` when `isInspectable` goes false;
  `BrowserPageSource.swift` reads the `WebMainResource` of
  `WKWebView.createWebArchiveData`'s property list, refusing one whose
  `WebResourceMIMEType` fails `BrowserPageSource.isText(mimeType:)`; Empty Caches is
  `WKWebsiteDataStore.removeData(ofTypes:modifiedSince:)`. UIKit has no menu
  bar on iPhone; on iPad and Mac Catalyst a `UIMenu` added in
  `buildMenu(with:)` before `.window`, rebuilt with `setNeedsRebuild()` when
  the setting changes.
- **WinUI 3**: A `MenuBarItem` titled "Developer" inserted into the window's
  `MenuBar.Items` before the Window `MenuBarItem` while the setting is on and
  removed when it is off; `MenuFlyoutSubItem` for Open Page With, User Agent
  and the deferred submenus, `RadioMenuFlyoutItem` with a shared `GroupName`
  for User Agent, `MenuFlyoutItem.KeyboardAccelerators` holding
  `KeyboardAccelerator` (`Modifiers="Control,Menu,Shift"`, `Key="I"`) for the
  shortcuts, `IsEnabled="False"` for the deferred items, and in a WebView2
  host `CoreWebView2.OpenDevToolsWindow()` for the inspector items,
  `CoreWebView2Profile.ClearBrowsingDataAsync(CoreWebView2BrowsingDataKinds.DiskCache)`
  for Empty Caches and `Launcher.LaunchUriAsync` with `LauncherOptions.TargetApplicationPackageFamilyName`
  for Open Page With.

