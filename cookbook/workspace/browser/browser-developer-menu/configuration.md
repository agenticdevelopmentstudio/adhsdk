
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `settings` | `SettingsStore` | `UserSettings.shared` | Where Developer Mode and the user agent choice are read and written. |
| `frontPane` | `() -> WebBrowserPaneViewController?` | `BrowserDeveloperMenu.frontPane()` | The pane the page items act on, asked each time. |
| `showSettings` | `(SettingsDestination) -> Void` | none (required) | Opens the host's settings window at `.developer` or `.userAgent`. |
| `inspector` | `BrowserWebInspector` | `BrowserWebInspector()` | The route to WebKit's inspector object; its selector defaults to `_inspector`. |
| `macName` | `String` | the computer's localized name, else "This Mac" | Title of the third item. |
| `applications` | `(URL) -> [URL]` | `BrowserDeveloperMenu.webBrowsers(toOpen:)`: the apps `NSWorkspace` says open the URL and also open `.html` | The web browsers that can open a URL. |
| `openWithApplication` | `(URL, URL) -> Void` | `BrowserDeveloperMenu.open(_:withApplicationAt:)` | Opens a URL with an app. |
| `browser.web_inspector_enabled` | Bool setting | `false` | Developer Mode: the menu is shown exactly while it is true. |
| `browser.user_agent_choice` | `BrowserUserAgentChoice` setting (`app`, `safari`, `custom`) | `app` | Written by User Agent's items. |
| `ADH_DEVELOPER_INSPECTOR_SELECTOR` | environment, Debug only | unset | Replaces `_inspector` so a check can see the inspector items disabled. |

