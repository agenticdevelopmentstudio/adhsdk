
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| level.title | "Sites" | Rail level title |
| level.empty | "No sites yet" | Rail empty label and list empty state title |
| common.loading | "Loading…" | Loading states |
| common.managers-only | "Only people who manage this workspace's sites can create one" | Tooltip on a member's disabled create buttons |
| detail.scope-error | "Couldn't load this workspace's sites." | Scope failed |
| detail.no-ecosystem | "This workspace has no ecosystem yet." | Scope none |
| detail.feature-off | "Sites isn't turned on for this workspace yet." | Feature guard |
| detail.feature-off-ecosystem | "Sites isn't turned on for this ecosystem yet." | Feature guard, scoped to a named ecosystem |
| list.error | "Couldn't load the sites." | List read failed |
| visitor.empty | "Nothing to see here" / "<owner> has no public sites right now." | Visitor list with no active site |
| visitor.subtitle | "@<owner> · Sites" | Visitor list header |
| visitor.updated | "Updated <ago>" | Visitor site card |
| visitor.not-available | "This site is not available" | Visitor site gone, or a manager path |
| visitor.not-available-body | "It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with." | Visitor not available |
| visitor.sign-in | "Sign in" | Visitor not available, signed out |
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
| wizard.steps | "Starting point", "Name", "Arrange (Custom only)", "Access and lifespan", "Done" | Wizard step track |
| wizard.create | "Create site" / "Creating…" | Wizard Create button |
| wizard.checking | "Checking…" | Wizard Next and layout Save while validating |
| wizard.faults | "The page can't be saved yet:" | Wizard Arrange faults |
| wizard.mcp | "Models can do the same through MCP: the hub's MCP server has the same set-data and append-log tools." | Wizard Done |
| slug.pattern | "Use lower-case letters, digits and hyphens." | Slug problem |
| slug.reserved | "That address is reserved." | Slug problem |
| slug.taken | "A site already uses that address." | Slug problem |
| arranger.empty-settings | "Select an element to edit its settings." | Arranger Settings column |
| arranger.drop | "Drag an element here, or click one in the palette to add it at the end" | Arranger drop zone |
| prop.remove | "Remove element" | Prop editor |
| layout.member | "Only people who manage this workspace can change a site's layout." | Member on layout |
| layout.faults | "The layout can't be saved yet:" | Layout faults |
| files.subtitle | "Images and documents the page can show or link to." | Files card |
| files.drop | "Drop files here, or choose files" | Files drop zone |
| files.needs-active | "Activate the site to add files" | Files drop zone on a site that is not active |
| files.empty | "No files yet." | Files card |
| files.delete-body | "Removes the file from the site. A page that shows or links to it shows nothing there." | File delete confirm |
| time.units | "s", "min", "h", "day"/"days", "ago", "no timer" | `site-time.ts` wording |

These keys describe intent, not an implemented lookup: every string is an English literal in the source, with no resource file or i18n call. Plurals are English-only (`n === 1` checks). Byte sizes use `formatBytes` from `@adh-sdk/ui`.

