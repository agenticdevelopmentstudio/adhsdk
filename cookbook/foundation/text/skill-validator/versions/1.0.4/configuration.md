
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `nameMax` | `Int` | 64 | Longest skill name, in UTF-16 units; the hub's `SKILL_NAME_MAX`. |
| `descriptionMax` | `Int` | 1024 | Longest description; `SKILL_DESCRIPTION_MAX`. |
| `bodyMax` | `Int` | 100000 | Longest body; `SKILL_BODY_MAX`. |
| `filePathMax` | `Int` | 255 | Longest file path; `SKILL_FILE_PATH_MAX`. |
| `fileContentMax` | `Int` | 256000 | Longest file content; `SKILL_FILE_CONTENT_MAX`. |
| `filesMax` | `Int` | 32 | Most files per skill; `SKILL_FILES_MAX`. |

The constants are `static let`, so a caller cannot change them. The component reads no environment variable and no settings key and has no injected dependency.

