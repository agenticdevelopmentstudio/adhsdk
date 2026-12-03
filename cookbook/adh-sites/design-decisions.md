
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

- **Decision**: Settings Save sends one PATCH with only the changed fields, built by plain functions outside React.
  **Rationale**: The backend refuses an empty body, a partial body never overwrites a field changed elsewhere, and the rules are tested without a render.
  **Approved**: pending

- **Decision**: A view's writes are owned by the pane and shared with its header controls and banner, and the pane shows the most recent failure under the header.
  **Rationale**: The header controls are portalled into the detail header, where they cannot draw an error; one place for failures means one message, the newest.
  **Approved**: pending

- **Decision**: The settings form diffs against the site it was seeded from, re-seeding after a save and on Discard.
  **Rationale**: The site read polls, so diffing against the latest read would turn someone else's change into a pending edit that Save would revert; re-seeding from the saved site leaves a backend-normalised value clean.
  **Approved**: pending

- **Decision**: The form refuses a reserved slug (`RESERVED_SITE_SLUGS` in `sites-path.ts`) before saving, though the backend refuses it too.
  **Rationale**: The grammar owns those first segments, so a site slugged `archived` could not be opened from these paths, and `new` opens the new site wizard. Checking in the client fails faster and keeps the list beside the grammar that needs it.
  **Approved**: pending

- **Decision**: A failed background refetch of an open site keeps the cached site on screen with the error inline.
  **Rationale**: The site polls every 30 seconds, so one transient failure would otherwise blank a page that is still accurate; the full error replaces the page only when nothing is cached.
  **Approved**: pending

- **Decision**: Template names, lifespan tone colours and the next sweep step each have one shared definition (`siteTemplateName`, `LIFESPAN_TONE_CLASS`, `nextSweepStep`).
  **Rationale**: The rail, the tables, the header and the settings card word and colour the same facts; one definition keeps them from drifting apart.
  **Approved**: pending

- **Decision**: The wizard is a route (`new`, `new/<template>`) drawn as a dialog over the list, and a member at that route sees only the list.
  **Rationale**: A template starter can link straight to Name, the browser's Back closes the wizard, and the list stays behind it; the backend refuses a member's create, so the client never offers it.
  **Approved**: pending

- **Decision**: Custom sites are arranged in the wizard and checked by the backend's validator before Create; template sites skip Arrange and send only their key.
  **Rationale**: The validator is the one judge of a page, so a fault shows on the step that made it rather than as a refused create; a template's page is already valid and stays linked to its key.
  **Approved**: pending

- **Decision**: The slug follows the title until it is edited by hand, and its rules (pattern, reserved slugs, the slug a title gives) mirror the backend's. The reserved set spreads the path grammar's `RESERVED_SITE_SLUGS` and adds only the route segments.
  **Rationale**: Most people never need to touch the slug, and a slug checked in the client as it is typed means the backend's refusal is the rare case of a site created elsewhere in the meantime. Building on the grammar's own list keeps the two from drifting: a segment the grammar claims is reserved in the wizard too.
  **Approved**: pending

- **Decision**: The arranger is one component, used by the wizard and by the layout view, over pure document edits that refuse in place of erroring.
  **Rationale**: One arranger means one set of rules for creating and changing a page; pure edits test without a render, and a refused edit returning the same document lets the component tell "nothing happened" by identity.
  **Approved**: pending

- **Decision**: A palette chip is disabled with its reason rather than failing when pressed, and adds into the selected container when that container accepts it.
  **Rationale**: The reader learns the page's limits before trying, and placing an element where the selection is matches how the page is being built.
  **Approved**: pending

- **Decision**: A layout save sends only `{ document }`, after the validator passes it.
  **Rationale**: Changing a page must not change anything else about the site, and leaving the template key keeps the site's template name; the validator is checked first so a refused save never leaves the reader guessing.
  **Approved**: pending

- **Decision**: The Done step shows the exact `adh` commands for the new site, built from its page alone, with placeholders where the values go.
  **Rationale**: The next thing a new site needs is data; a command that works when pasted, against the key the page actually reads, is the shortest path to a live page. A template's sample data is the gallery's demo content, not the reader's: putting it in the command pasted someone else's text, with escaped line breaks, into the new site.
  **Approved**: pending

- **Decision**: The wizard dialog keeps one size on every step and scrolls its body.
  **Rationale**: A dialog that resized per step moved its buttons under the pointer and wrapped its step track; one size, with the body scrolling, keeps every control where it was.
  **Approved**: pending

- **Decision**: The Files card checks size and type in the browser, uploads straight to storage, and names each backend refusal in a sentence.
  **Rationale**: A file that would be refused never costs an upload; presigned uploads keep the bytes off the API; and the reader is told what to do, not a code.
  **Approved**: pending

- **Decision**: Access and Lifespan are one pair of shared fields used by settings and the wizard.
  **Rationale**: The same choices read the same way in both places, and a fix to one is a fix to both.
  **Approved**: pending

- **Decision**: The Archived card follows the path only towards open: the archived path unfolds it, and leaving that path does not fold it.
  **Rationale**: A reader who unfolded the card by hand keeps it open, while the rail's Archived row still always shows it.
  **Approved**: pending

- **Decision**: Log streams have no Clear, and Clear on data is disabled on a site that is not active.
  **Rationale**: The backend has no route to clear a log stream and refuses data writes on a site that is not active, so the controls match what the backend allows.
  **Approved**: pending

- **Decision**: A visitor gets its own component, `AdhSitesVisitorFeature`, at the same paths, rather than a third role inside `AdhSitesFeature`.
  **Rationale**: The member feature rests on a workspace scope, a tenant and the rail stack, none of which a signed-out reader has. A separate entry needs none of them, shares the grammar, the badges, the clock and the data hooks, and has no management control to hide.
  **Approved**: pending

- **Decision**: The visitor view draws one not-available state for a private, inactive, archived or missing site and for every manager path, and lists only active sites.
  **Rationale**: Saying "private" or "inactive" would tell a stranger the site exists. Sign in is offered only when signed out, because a signed-in visitor is already the account it would have been shared with, or is not.
  **Approved**: pending
