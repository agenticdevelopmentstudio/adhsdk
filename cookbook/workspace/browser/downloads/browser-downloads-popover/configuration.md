
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `manager` | `BrowserDownloadManager` | none (required) | The running downloads and the cancel action. |
| `history` | `BrowserDownloadsStoring?` | `nil` | Where finished downloads are read from. |
| `now` | `() -> Date` | the current time | What the 24 hours are counted back from. |
| `fileExists` | `(String) -> Bool` | the file system | Whether a finished file is still there. |
| `showAllDownloads` | static `(() -> Void)?` | `nil` | What Show All Downloads does; the host sets it once. |

