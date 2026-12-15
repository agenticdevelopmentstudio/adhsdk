
- **Decision**: The feature is one mounted component that takes the workspace slug, the path below `/<workspace>/sites` and a `navigate` callback, and owns the grammar below that prefix.
  **Rationale**: The host keeps routing and URL building; the package keeps every view decision. The grammar is plain functions so the host's server page reads the same rules.
  **Approved**: pending

- **Decision**: A site's address is built from the ecosystem's handle (`siteHandle`, or the site's own `address`), never from the workspace slug.
  **Rationale**: The first segment of `/<handle>/sites/<slug>` names the site's ecosystem, which is the workspace's own slug only for the workspace's own ecosystem; a named ecosystem has a handle of its own, and a slug is unique only within it. A pane that does not know the handle yet shows none (`…`) rather than a wrong one.
  **Approved**: pending

- **Decision**: The visitor feature reports a moved site through an optional `onMoved(path)` and never navigates itself.
  **Rationale**: A public site is redirected by the host's server before the page draws, but a site only a signed-in reader may see is known only after the owner list loads; the host owns the URL, as it owns the prefix, so the feature hands it the path and a host that does not redirect passes nothing.
  **Approved**: pending

- **Decision**: The role decides the routes: a manager reads the ecosystem's manager routes and sees every control; a member reads the visitor list for the workspace handle and sees none.
  **Rationale**: The backend's visitor list is what a member may see, and the manager routes are what a manager may change, so the client never shows a control the backend would refuse.
  **Approved**: pending

- **Decision**: The feature keeps one clock, reset every 30 seconds by the scope provider, and every relative time is computed from it.
  **Rationale**: Every time on the page moves together, none is computed from `Date.now()` during render, and `untilText` never reads below `1 min` because a seconds count would be stale before the next tick.
  **Approved**: pending

- **Decision**: Settings Save sends one PATCH with only the changed fields, the layout's document among them, built by plain functions outside React.
  **Rationale**: The backend refuses an empty body, a partial body never overwrites a field changed elsewhere, and the rules are tested without a render. Folding the layout into the same draft means one Save for everything the dialog shows.
  **Approved**: pending

- **Decision**: A site's writes are owned by its pane and shared with its button bar, and the pane shows the most recent failure under the summary line.
  **Rationale**: The bar's buttons sit in the pane, directly under the title row, so the failure shows beside what caused it; one place for failures means one message, the newest.
  **Approved**: pending

- **Decision**: The Settings topic diffs against the site it was seeded from.
  **Rationale**: The site read polls, so diffing against the latest read would turn someone else's change into a pending edit that Save would revert.
  **Approved**: pending

- **Decision**: The Settings topic refuses a reserved slug (`RESERVED_SITE_SLUGS` in `sites-path.ts`) before saving, though the backend refuses it too.
  **Rationale**: The grammar owns those first segments, so a site slugged `archived` could not be opened from these paths, and `new` opens the new site wizard. Checking in the client fails faster and keeps the list beside the grammar that needs it.
  **Approved**: pending

- **Decision**: A failed background refetch of an open site keeps the cached site on screen with the error inline.
  **Rationale**: The site polls every 30 seconds, so one transient failure would otherwise blank a page that is still accurate; the full error replaces the page only when nothing is cached.
  **Approved**: pending

- **Decision**: Template names, lifespan tone colours and the next sweep step each have one shared definition (`siteTemplateName`, `LIFESPAN_TONE_CLASS`, `nextSweepStep`).
  **Rationale**: The summary line, the Archived table, the settings dialog and the wizard word and colour the same facts; one definition keeps them from drifting apart.
  **Approved**: pending

- **Decision**: The wizard is a route (`new`, `new/<template>`) drawn as a dialog over the select hint, and a member at that route sees only the select hint.
  **Rationale**: A link can open the wizard on Name with a template chosen, the browser's Back closes the wizard, and the stack stays behind it; the backend refuses a member's create, so the client never offers it.
  **Approved**: pending

- **Decision**: Custom sites are arranged in the wizard and checked by the backend's validator before Create; template sites skip Arrange and send only their key.
  **Rationale**: The validator is the one judge of a page, so a fault shows on the step that made it rather than as a refused create; a template's page is already valid and stays linked to its key.
  **Approved**: pending

- **Decision**: The slug follows the title until it is edited by hand, and its rules (pattern, reserved slugs, the slug a title gives) mirror the backend's. The reserved set spreads the path grammar's `RESERVED_SITE_SLUGS` and adds only the route segments.
  **Rationale**: Most people never need to touch the slug, and a slug checked in the client as it is typed means the backend's refusal is the rare case of a site created elsewhere in the meantime. Building on the grammar's own list keeps the two from drifting: a segment the grammar claims is reserved in the wizard too.
  **Approved**: pending

- **Decision**: The arranger is one component, used by the wizard and by the Design topic's Layout, over pure document edits that refuse in place of erroring.
  **Rationale**: One arranger means one set of rules for creating and changing a page; pure edits test without a render, and a refused edit returning the same document lets the component tell "nothing happened" by identity.
  **Approved**: pending

- **Decision**: A palette chip is disabled with its reason rather than failing when pressed, and adds into the selected container when that container accepts it.
  **Rationale**: The reader learns the page's limits before trying, and placing an element where the selection is matches how the page is being built.
  **Approved**: pending

- **Decision**: A changed layout is checked by the validator before Save sends anything, and its PATCH never carries `templateKey`.
  **Rationale**: Changing a page must not change what template the site says it came from; the validator runs first so a refused save never leaves the reader guessing.
  **Approved**: pending

- **Decision**: The Done step shows the exact `adh` commands for the new site, built from its page alone, with placeholders where the values go.
  **Rationale**: The next thing a new site needs is data; a command that works when pasted, against the key the page actually reads, is the shortest path to a live page. A template's sample data is the gallery's demo content, not the reader's: putting it in the command pasted someone else's text, with escaped line breaks, into the new site.
  **Approved**: pending

- **Decision**: The wizard is built to the multi-step-dialog block: one size on every step, one footer with Back at the left, and only the steps that apply listed.
  **Rationale**: A dialog that resized per step moved its buttons under the pointer and wrapped its step track; one size, with the body scrolling, keeps every control where it was, and a track that lists Arrange for a template counted a step the reader never sees.
  **Approved**: pending

- **Decision**: The Files topic checks size and type in the browser, uploads through the hub in one PUT, and names each backend refusal in a sentence.
  **Rationale**: A file that would be refused never costs an upload; one PUT through the hub keeps the browser off the storage origin; and the reader is told what to do, not a code.
  **Approved**: pending

- **Decision**: Access and Lifespan are shared fields (`SiteVisibilityField`, `SiteLifespanFields`) used by the Settings topic and the wizard.
  **Rationale**: The same choices read the same way in both places, and a fix to one is a fix to both.
  **Approved**: pending

- **Decision**: Archived sites are a detail of their own, opened by the "Archived (N)" row at the end of the rail, with their acts in a bar over a selectable table.
  **Rationale**: The former card under the list table had row buttons and folded open and shut; with the list moved into the rail, a full-pane table with a bar is the same shape as every other topic (hierarchical-topic-detail `end-with-non-record-rows`).
  **Approved**: yes

- **Decision**: Log streams have no Clear, and Clear… on data is disabled on a site that is not active.
  **Rationale**: The backend has no route to clear a log stream and refuses data writes on a site that is not active, so the bar matches what the backend allows.
  **Approved**: pending

- **Decision**: A visitor gets its own component, `AdhSitesVisitorFeature`, at the same paths, rather than a third role inside `AdhSitesFeature`.
  **Rationale**: The member feature rests on a workspace scope, a tenant and the rail stack, none of which a signed-out reader has. A separate entry needs none of them, shares the grammar, the badges, the clock and the data hooks, and has no management control to hide.
  **Approved**: pending

- **Decision**: The visitor view draws one not-available state for a private, inactive, archived or missing site and for every manager path, and lists only active sites.
  **Rationale**: Saying "private" or "inactive" would tell a stranger the site exists. Sign in is offered only when signed out, because a signed-in visitor is already the account it would have been shared with, or is not.
  **Approved**: pending

- **Decision**: The list is the rail. The detail with nothing selected is the select hint, and a site row carries its title and a state icon with no subtitle.
  **Rationale**: The former list table repeated the rail beside it, and row subtitles (template, state, time) made every row two lines that said what the summary line says. The no-row-subtitles rule holds for every hub list; this redesign fixes Sites, and the other lists are named as known gaps in the planning record.
  **Approved**: yes

- **Decision**: A site opens six topics for a manager, Page, Settings, Design, Data, Files and CLI, each under a title row and a button bar; Page's bar is the site's, with the summary line under it, and the other bars hold only their own actions, as the approved site-detail mockup draws them.
  **Rationale**: The Data and Files cards were stacked on the settings page, away from the page they feed; as topics they sit one click from the page, and the frame tells the reader which site they are in.
  **Approved**: yes

- **Decision**: The site's button bar sits in the detail pane, directly under the title row, and holds the site's acts; the title row holds only the title, the actions slot, API and help.
  **Rationale**: Controls hoisted into the detail header were crowded beside the title and could not draw their own errors; one bar in the pane is the same for every feature on the host (detail-header `title-row-contents`, button-bar `settings-at-the-right`).
  **Approved**: yes

- **Decision**: The site's facts (state, visibility, lifespan, template, last data, address) are a read-only summary line; they change only in Settings.
  **Rationale**: The former header held a state menu, a visibility menu and a lifespan control, three ways to change settings outside Settings; a line of facts tells the reader where the site stands without inviting a change by accident.
  **Approved**: yes

- **Decision**: Settings and Design are topics of their own, panes beside Page, Data, Files and CLI; there is no settings dialog. Settings is one scrolling pane of cards with one Save; the layout is the Design topic's, with a Layout and a Preview.
  **Rationale**: A modal hid the site it was editing and held three unrelated jobs (naming, access and lifespan, the layout). As topics they sit one click from the page and from each other, the layout can be previewed with the site's live data while it is edited, and the settings stay a short set of cards. This replaces the phase 5 dialog, which had itself replaced two interim panes.
  **Approved**: yes

- **Decision**: The retention for archived sites is 1 to 90 days in the dialog, set for every site at once from the Archived bar.
  **Rationale**: The approved mockup offers 1 to 90; the backend accepts up to 365, so a longer value set elsewhere still reads correctly and only the dialog refuses to save one.
  **Approved**: pending

- **Decision**: The empty list offers one New site action and no template starters.
  **Rationale**: The starters repeated the wizard's first step; one action leads to the same gallery with the room to show it.
  **Approved**: pending

- **Decision**: A site with a page and no data tells a manager, per part of the page, what is missing in a visitor's words and the way to the Data topic, where it is filled in; a visitor sees one plain empty state and never a hole.
  **Rationale**: The former placeholder, "<Element type>: waiting for data", named an internal type and said nothing of how to fix it (empty-state `no-internal-names`). The commands come from one place (`sitePartCommands`, shown only in the CLI topic through `siteCliCommands`), so no other topic names the command line or MCP. Phase 6 builds this; until then the Data bar copies an interim command per key, filled with the key's current value.
  **Approved**: yes

- **Decision**: The Data and Files feet name the count and the total size and no limit.
  **Rationale**: The site's data and storage limits are not on the wire to the feature, so a foot that named them would be guessing; the backend's refusal still names the storage limit when an upload hits it.
  **Approved**: pending

- **Decision**: A site's Page, Data and Files frames draw from the site's row in the live list (`frameFromList`) while its own read runs; Design and CLI wait for the read.
  **Rationale**: The frame is the row's facts, so drawing it at once removes a flash of loading on every rail click; the Design and CLI topics need the document the row does not carry, so they wait rather than seed an editor that would change under the reader.
  **Approved**: pending

- **Decision**: A part's name and line come from a table of element types in the Sites feature, not from the site catalog.
  **Rationale**: The catalog names element types for the person arranging a page ("Markdown", "File link"), and it is a snapshot of the backend's, so words added to it would be lost on the next sync. A waiting state speaks about what a visitor sees there, which is the feature's to say.
  **Approved**: pending

- **Decision**: The Data topic has no "Copy push command"; the CLI topic is where the commands live, one per data key the page reads, plus an upload and a log append.
  **Rationale**: A manager who is on the Data topic is filling in values, which Edit does in a form with no command to learn; the commands are for sending data from a terminal, which is its own topic, and showing them in the waiting states and the wizard taught a command line to people who had not asked for one.
  **Approved**: pending

- **Decision**: The Files topic says where each file is shown (`Shown in`) and changes it from the same row (`Edit…`), and Upload… asks the same question before anything is sent, applying the answer in one layout save once every upload has landed.
  **Rationale**: A manager uploading a file nearly always wants it on the page; asking first saves a trip to the Design topic, and saving once after the uploads means a failed upload never leaves the page pointing at a file that is not there. Only literal props count, because a bound value is the data's and changes without the layout.
  **Approved**: pending

- **Decision**: A file's name is kept exactly as uploaded, and `invalid_file_path` no longer asks the reader to rename.
  **Rationale**: Names come from people's own files (a macOS screenshot carries a narrow no-break space, others `?`, `#`, accents or emoji); files are served by id, so the name never enters a URL and the hub has no reason to refuse it. The sentence is kept only for an older hub.
  **Approved**: pending
