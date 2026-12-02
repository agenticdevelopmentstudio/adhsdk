
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| level.title | "Sites" | Rail level title |
| level.empty | "No sites yet" | Rail empty label and list empty state title |
| common.loading | "Loading…" | Loading states |
| common.coming-soon | "Coming in the next release" | Tooltip on the disabled create buttons |
| detail.scope-error | "Couldn't load this workspace's sites." | Scope failed |
| detail.no-ecosystem | "This workspace has no ecosystem yet." | Scope none |
| detail.feature-off | "Sites isn't turned on for this workspace yet." | Feature guard |
| list.error | "Couldn't load the sites." | List read failed |
| list.subtitle | "Small live pages that you or your models publish and feed with data." | List heading |
| archived.title | "Archived (<n>)" | Rail row and disclosure title |
| archived.delete-after | "Archived sites are deleted after <n> days" | Archived card foot, settings |
| delete.body | "Removes the page, its data, its logs and its files now. This cannot be undone." | Delete confirms |
| view.missing | "This site doesn't exist" | Missing site |
| banner.inactive | "This site is inactive. Data pushes are refused." | Inactive banner |
| banner.archived | "This site is archived." | Archived banner |
| settings.member | "Only people who manage this workspace can change a site's settings." | Member on settings |
| settings.slug-taken | "Another site already uses this slug. Choose another." | Slug refusal |
| settings.slug-reserved | "This slug is reserved. Choose another." | Slug refusal |
| data.clear-needs-active | "Activate the site to clear its data" | Clear tooltip on a site that is not active |
| time.units | "s", "min", "h", "day"/"days", "ago", "no timer" | `site-time.ts` wording |

These keys describe intent, not an implemented lookup: every string is an English literal in the source, with no resource file or i18n call. Plurals are English-only (`n === 1` checks). Byte sizes use `formatBytes` from `@adh-sdk/ui`.

