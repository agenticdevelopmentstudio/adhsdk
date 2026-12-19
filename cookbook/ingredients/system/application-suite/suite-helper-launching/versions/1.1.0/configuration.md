
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | required | Names the helpers. |
| `hostBundleURL` | URL | `Bundle.main.bundleURL` | The host whose `Contents/Helpers/` is searched. |
| `quitTimeout` | seconds | 5 | How long a quit waits for a helper to end. |
| `processes` | process control | NSWorkspace | Opens, lists and terminates; tests pass a fake. |
