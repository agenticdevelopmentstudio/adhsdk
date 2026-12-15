
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| live.gone | "This site is not available." | LiveSite note when the feed status is gone |
| live.error-fallback | "This site could not be loaded." | LiveSite alert when the feed gives no error text |
| live.no-page | "This site has no page yet." | LiveSite note when the document has no page shape |
| placeholder.drawn-twice | "drawn twice" | Placeholder reason, id placed again |
| placeholder.too-deep | "nested too deep" | Placeholder reason, container too deep |
| placeholder.not-in-catalog | "not in this catalog" | Placeholder reason, unknown type |
| placeholder.not-in-document | "not in this document" | Placeholder reason, missing id |
| placeholder.failed | "could not be drawn" | Placeholder reason, a throw |
| file-link.refused | "This file link is not allowed." | file-link when the file rule refuses the reference |
| file-link.missing | "This file is not available." | file-link when the site holds no such file |
| empty.links | "No links." | link-list with no links |
| empty.rows | "No rows." | table default `emptyText` |
| empty.events | "No events yet." | timeline with no events |
| empty.log | "No log lines yet." | log-stream with no lines |

These keys describe intent, not an implemented lookup: the source hardcodes every string as an English literal, with no resource file, i18n call or override prop. Site content (titles, labels, text) comes from the document, or for an empty title or subtitle from the site's own title and description, and is not translated by the package. The words for missing data are the host's (`renderEmptyPart`, `unfed`), so the package has none. Numbers shown by `stat-tile` and `scalarText` use `toLocaleString()` with the host's locale. A file list's sizes use `formatBytes` from `@adh-sdk/ui`. A file's name is shown as it was uploaded, whole, never translated or cut.

