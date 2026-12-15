
| String Key | Default (en) | Context |
|-----------|-------------|---------|
| level.title | "Sites" | Rail level title |
| level.new | "New site" | The list toolbar's + label |
| level.empty | "No sites yet" | Rail empty label and the list's empty state title |
| level.loading | "Loading…" | Rail empty label while the list loads |
| common.managers-only | "Only people who manage this workspace's sites can create one" | Tooltip on a member's disabled + and New site |
| detail.loading | "Loading sites…" / "Reading this workspace's sites." | Detail panel while the scope or list loads |
| detail.scope-error | "Couldn't load this workspace's sites" / "<what happened>" / "Try again" | Scope or list failed |
| detail.no-ecosystem | "This workspace has no ecosystem yet." | Scope none |
| detail.feature-off | "Sites isn't turned on for this workspace" | Feature guard |
| detail.feature-off-ecosystem | "Sites isn't turned on for this ecosystem" | Feature guard, scoped to a named ecosystem |
| detail.feature-off-body | "Sites is a feature of the workspace's ecosystem. Someone who manages the ecosystem can turn it on under Ecosystems, in the ecosystem's Features." / "Open Ecosystems" | Feature guard |
| hint.manager | "Select a site to view or edit it here." / "A site is a small live page that you or your models publish and feed with data. Pick one from the list, or add one with + in the list's toolbar." | Select hint, manager |
| hint.member | "Select a site to view it here." / "These are the sites this workspace shares with you." | Select hint, member |
| list.empty-body | "A site is a small live page at <address>. You pick a starting layout, then send it data. The page updates as the data arrives." | "No sites yet" |
| topic.names | "Page", "Settings", "Design", "Data", "Files", "CLI" | A site's topics |
| topic.title | "<Topic> (<site name>)" | Topic pane title |
| bar.buttons | "Deactivate", "Activate", "Extend", "Open Site" | A site's button bar |
| summary.lifespan | "Goes inactive in <until>", "Archived in <until>", "Deleted in <until>", "Never goes inactive", "Never archived", "Never deleted" | Summary line |
| summary.last-data | "Last data <ago>" / "No data yet" | Summary line |
| summary.copy | "Copy address" | Summary line |
| notice.inactive | "This site is inactive. Visitors see "not available" and data pushes are refused until it is activated." | Notice over an inactive site |
| archived.title | "Archived (<n>)" / "Archived" | Rail row; archived detail title |
| archived.delete-after | "Delete after: <n> day(s)…" | Archived bar |
| archived.foot | "<n> archived site(s) · They do not serve and refuse data · Each is deleted <n> day(s) after it was archived" | Archived table foot |
| archived.error | "Couldn't load the archived sites" / "Try again" | Archived read failed |
| archived.empty | "No archived sites" / "A site moves here when it is archived, by you or by its lifespan. It can be activated again until it is deleted." | Archived empty state |
| archived.retention | "Delete archived sites after" / "Applies to every archived site in this ecosystem." / "Between 1 and 90. Sites already archived keep the date they were given." | Retention dialog |
| archived.delete | "Permanently delete <site name>?" / "Permanently delete <n> sites?" / "Deleting a site deletes its page, data, logs and files. This cannot be undone." / "Permanently delete" | Archived delete confirm |
| delete.body | "Removes the page, its data, its logs and its files now. This cannot be undone." | Danger zone delete |
| view.missing | "This site doesn't exist" / "It may have been deleted or renamed." / "Back to Sites" | Missing site, on the Page topic |
| view.error | "Couldn't load this site" / "Try again" | Site read failed |
| pane.loading | "Loading data", "Loading files", "Loading archived sites", "Loading the settings", "Loading the layout", "Loading the commands" | `TableSkeleton` accessible names |
| settings.title | "Settings (<site name>)" | Settings topic title |
| settings.cards | "General", "Access", "Lifespan", "Danger zone" | Settings topic cards |
| design.views | "Layout", "Preview" | Design topic's split-view control |
| design.faults | "The layout can't be saved yet:" / "There are more problems than these." / "Couldn't check the layout." | Design Save refused |
| cli.lines | "Send this site its data from a terminal with the `adh` command line. Each command is ready to copy." / "A model connected through MCP can do the same with its sites tools." | CLI topic |
| settings.section-lines | "How the site is named and how it looks.", "Who can open the site.", "When the site goes inactive and when it is archived.", "What the page shows and in what order. Saved with the rest of the settings.", "These act at once, after a confirmation. They are not part of Save." | Each section's opening line |
| settings.markers | "unsaved changes", "has an error" | Section dots' accessible names |
| settings.footer | "Cancel", "Save", "Saving…", "Checking…" | Settings footer |
| settings.slug-taken | "Another site already uses this slug. Choose another." | Slug refusal |
| settings.slug-reserved | "This slug is reserved. Choose another." | Slug refusal |
| settings.slug-hint | "Changing the slug changes the address. The old one stops working." | General section |
| settings.layout-faults | "The layout can't be saved yet:" / "There are more problems than these." | Layout check |
| settings.archive | "Archive this site" / "It stops serving and refuses data. You can activate it again for <n> day(s)." / "Archive…" | Danger zone |
| settings.archive-confirm | "Archive “<name>”?" / "It stops serving and refuses data. You can activate it again for <n> day(s), after which it is deleted." / "Archive" | Archive confirm |
| settings.delete | "Delete this site" / "Removes the page, its data, its logs and its files now. This cannot be undone." / "Delete…" | Danger zone |
| settings.delete-confirm | "Permanently delete “<name>”?" / "Deleting a site deletes its page, data, logs and files. This cannot be undone." / "Type <slug> to confirm" / "Permanently delete" / "Deleting…" | Delete confirm |
| settings.guard | "Your changes to this site's settings have not been saved." | Settings exit guard |
| unsaved.title | "Discard unsaved changes?" / "Discard" / "Stay" | Settings and wizard exit guard |
| data.clear-needs-active | "Activate the site to clear its data" | Clear… tooltip on a site that is not active |
| data.clear-log | "A log stream can't be cleared" | Clear… tooltip on a log stream |
| data.title | "Data (<site name>)" | Data topic title |
| data.error | "Couldn't load this site's data" / "Try again" | Data or log read failed |
| data.row-actions | "Edit", "View", "Clear…" | Data topic rows |
| data.clear-off | "Activate the site to clear its data" | Clear… on a site that is not active |
| data.foot | "<n> keys and logs · <size>" / "1 key and log · <size>" | Data table foot |
| data.empty | "No data yet" / "Nothing has been pushed to this site." | Data topic |
| data.clear | "Clear <key>?" / "Removes this data key from the site. The page shows it as empty until data is pushed again." | Data clear confirm |
| files.bar | "Upload…", "Copy reference", "Open", "Delete…", "Cancel upload", "Dismiss" | Files topic bar |
| files.columns | "File", "Shown in", "Size", "Uploaded", "Edit" (screen readers only) | Files table headers |
| files.shown-in | "Not shown on the page"; element names "File list", "File link", "Image", numbered " 1", " 2"… when repeated | Shown in column |
| files.edit | "Edit…" / "Edit… <name>" | Edit button and its accessible name |
| files.edit-dialog | "Where the page shows <name>" / "Check each part of the page that should show it." / "Save" / "Saving…" / "Cancel" | Edit dialog |
| files.upload-dialog | "Upload <name>" / "Upload <n> files" / "Check each part of the page that should show them." / "Upload" / "Uploading…" | Upload dialog |
| files.placement-notes | "Links <name> now; checking this replaces it." / "Shows <name> now; checking this replaces it." | File link and Image rows showing another file |
| files.placement-empty | "This page has no file list, file link or image." / "Nothing on this page can show this file." / "Nothing on this page can show these files." / "Add a file list" / "New file list" | Dialog with no rows |
| files.placement-errors | "This page can't take another element, so a file list can't be added." / "The layout can't be saved: <message>" / "The layout can't be saved." / "Couldn't check the layout." / "Couldn't save the layout." | Applying or saving the placement |
| files.refusals | "<name> is larger than a site allows for one file." / "<name> would put this site over its storage limit." / "This site already holds as many files as it can." / "The site isn't active. Activate it to add files." / "The site couldn't store <name>." / "Couldn't upload <name>." | Upload error rows |
| waiting.no-files | "<Name>: No files in this list yet" | A manager's empty file list on the page |
| files.uploaded | "Uploading…" / "Failed" | Uploaded column for an upload row |
| files.error | "Couldn't load this site's files" / "Try again" | Files read failed |
| files.foot | "<n> file(s) · <size> · Drop files anywhere on this pane to upload them" | Files table foot, active site |
| files.needs-active | "Activate the site to add files" | Files foot and Upload… tooltip on a site that is not active |
| files.empty | "No files yet" / "Upload images and documents the page can show or link to." | Files topic |
| files.delete-body | "Removes the file from the site. A page that shows or links to it shows nothing there." | File delete confirm |
| wizard.title | "New site" | Wizard header, before Done |
| wizard.steps | "Starting point", "Name", "Arrange", "Access and lifespan", "Done" | Wizard step track |
| wizard.lines | "Pick what the page starts as. You can change the layout later in Settings.", "What the site is called and where it lives.", "Drag elements into the page and set what each one reads." | Each step's opening line |
| wizard.slug-hint | "Lower-case letters, numbers and dashes. This is the address, and the name you push data to." | Name step |
| wizard.create | "Create site" / "Creating…" | Wizard action |
| wizard.checking | "Checking…" | Wizard Next while validating |
| wizard.faults | "The page can't be saved yet:" / "More problems were found than are listed." / "Couldn't check the layout." | Wizard Arrange faults |
| wizard.guard | "The new site has not been created." | Wizard exit guard |
| wizard.slug-taken | "The site was not created: the slug <slug> was taken a moment ago. Go back to Name and choose another." | Wizard create refused |
| wizard.done | "Site created" / "<title> is live and waiting for data." / "Close" / "Open site" | Wizard Done |
| wizard.data | "Fill in what it shows from the site's Data topic." | Wizard Done |
| waiting.manager | "This site has no data yet" / "The page is live, and it is empty because nothing has been sent to it. It has <n> parts. Fill them in from the Data topic, and each part appears here at once." / "Open Data" / "Listening. This page redraws by itself the moment the first value arrives." | Manager waiting state |
| waiting.part | "<Part name> has no data yet." / "no data yet" / "Open Data" | A part with no data |
| waiting.visitor | "Nothing has been published here yet" / "This page is set up but has not been sent anything to show. It fills in by itself when something arrives, so you can leave it open." | Visitor waiting state |
| waiting.no-page | "This site has no page yet" / "Its layout is empty, so there is nothing to draw. Add elements in its Design." / "Open Design" | A site with no element |
| visitor.empty | "Nothing to see here" / "<owner> has no public sites right now." | Visitor list with no active site |
| visitor.subtitle | "@<owner> · Sites" | Visitor list header |
| visitor.updated | "Updated <ago>" | Visitor site card |
| visitor.not-available | "This site is not available" | Visitor site gone, or a manager path |
| visitor.not-available-body | "It may be private, inactive, or it may not exist. If it was shared with you, sign in with the account it was shared with." | Visitor not available |
| visitor.sign-in | "Sign in" | Visitor not available, signed out |
| slug.pattern | "Use lower-case letters, digits and hyphens." | Slug problem |
| slug.reserved | "That address is reserved." | Slug problem |
| slug.taken | "A site already uses that address." | Slug problem |
| arranger.empty-settings | "Select an element to edit its settings." | Arranger Settings column |
| arranger.drop | "Drag an element here, or click one in the palette to add it at the end" | Arranger drop zone |
| prop.remove | "Remove element" | Prop editor |
| time.units | "s", "min", "h", "day"/"days", "ago", "no timer" | `site-time.ts` wording |

The `waiting.*` keys are the strings of the waiting states (`SiteWaiting.tsx`); the part names and lines are the feature's table in `site-push-commands.ts`; `cli.*` are the strings of `SiteCliPane.tsx`. These keys describe intent, not an implemented lookup: every string is an English literal in the source, with no resource file or i18n call. Plurals are English-only (`n === 1` checks). Byte sizes use `formatBytes` from `@adh-sdk/ui`.
