
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `pane` | `WebBrowserPaneViewController` | none (required) | The pane the window stands for; held weakly. |
| `host` | `SafariExtensionHost` | none (required) | The profile's extensions; held weakly. |
| `toolbar` | `SafariExtensionToolbar?` | `nil` | The extension buttons, refreshed as the front tab changes. |
| `onHostChange` | `(() -> Void)?` | `nil` | Called when the window must be made again. |

