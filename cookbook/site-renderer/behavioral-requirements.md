
### The renderer: input and walk

- **draw-root-in-order**: SiteRenderer MUST draw the ids in `document.root` in the order listed, each in its own keyed slot.
- **tolerate-malformed-document**: SiteRenderer MUST treat a `document.root` that is not an array as an empty list and a `document.elements` that is not an object as an empty map, and draw an empty page rather than throw.
- **fetch-nothing**: The root entry MUST NOT fetch data or authenticate; every value it draws comes from its props.
- **scope-container**: SiteRenderer MUST wrap the drawn page in one `div` carrying a `data-site-scope` attribute, with the classes `flex flex-col gap-4 text-apt-text`.
- **merge-class-name**: SiteRenderer MUST append the `className` prop to the scope container's classes.
- **default-empty-inputs**: SiteRenderer MUST treat an omitted `data`, `logs` or `files` prop as an empty object.

### The renderer: defaults and bindings

- **apply-catalog-defaults**: Before the document's props are applied, each element's props MUST start as the catalog defaults for its type.
- **skip-null-defaults**: A catalog prop whose default is `null` MUST NOT appear in the defaults, and an unknown type MUST have no defaults.
- **resolve-top-level-bindings**: SiteRenderer MUST replace each top-level prop value that is a binding with the value its JSON Pointer resolves to in `data`. A binding nested inside a prop value MUST NOT be resolved.
- **binding-shape**: A value MUST count as a binding only when it is a plain object holding `$data` as a string and no key but `$data` and an optional `$literal`. `bindingLiteral(binding)` MUST return its `$literal` (or `undefined`), and `siteBinding(pointer, literal)` MUST build one, leaving `$literal` out when the literal is `undefined`.
- **literal-fallback**: When a binding carries a `$literal` and resolves to `undefined`, `null` or `""`, SiteRenderer MUST set the prop to that literal, so the value the page was written with shows until data arrives; any other resolved value replaces it.
- **keep-default-when-unresolved**: When a binding with no `$literal` resolves to `undefined`, SiteRenderer MUST leave the prop as the default put there (or absent when there is none).
- **null-data-replaces-default**: When a binding with no `$literal` resolves to `null`, SiteRenderer MUST set the prop to `null`, replacing the default; only `undefined` leaves the default in place.
- **resolve-json-pointer**: `resolvePointer` MUST follow RFC 6901: the empty pointer is all of `data`; a pointer not starting with `/` resolves to `undefined`; each token is unescaped (`~1` to `/`, then `~0` to `~`); an object is walked by its own keys and an array by a decimal index with no leading zero; a missing key or an index at or past the length resolves to `undefined`.
- **ignore-non-object-props**: When an element's `props` is not a plain object (absent, an array, a string), SiteRenderer MUST use only the catalog defaults.

### The renderer: elements and placeholders

- **empty-part-for-missing-required**: When a prop the catalog marks required, or the element's file prop (`SITE_FILE_PROPS`: an `image`'s `src`, a `file-link`'s `file`), is still `undefined` after defaults and bindings, the element is an empty part. SiteRenderer MUST draw `renderEmptyPart(part)` in its place, inside the element's error boundary (**contain-render-throw**), when the host passed one, and nothing at all when it did not, so a visitor never sees a hole. `part` MUST hold the element's `id`, `type`, catalog `name`, the names of its missing required props (`missing`) and the JSON Pointers those props are bound to (`pointers`, empty when a missing prop is not bound).
- **no-file-chosen**: When the missing prop is the element's file prop and the document neither wrote nor bound it, `part` MUST also hold `noFile: true`, so a host can say no file was chosen rather than that data is awaited. A bound file prop with no data MUST NOT be marked `noFile`.
- **no-waiting-placeholder**: SiteRenderer MUST NOT draw a placeholder, an element's type or name, or the words "waiting for data" for an empty part. What a reader is told about missing data is the host's (the Sites manager's part block, [adhsdk.ingredient.adh-sites](cookbook:c476a083-02a4-44ae-ba3e-2544f7dfb3ee) `part-block`), worded per [adhsdk.ingredient.ui.components.display.empty-state](cookbook:e86eb195-1ec2-4b12-8a24-79f8c03f65ce) `no-internal-names`.
- **title-falls-back-to-site-title**: A `title` element whose `text` is absent, `null` or only whitespace after defaults and bindings MUST draw the `site` prop's `title`, so renaming a site renames its page heading, and its `slug` when that title is empty or only whitespace, as a site with no title is shown by its slug everywhere else. With no `site` given, or a site with neither, it MUST draw nothing.
- **subtitle-falls-back-to-description**: A `subtitle` element whose `text` is absent, `null` or only whitespace MUST draw the `site` prop's `description`, and MUST draw nothing when the site has no description (null, empty or only whitespace) or no `site` is given.
- **fallback-before-required-check**: The title and subtitle fallbacks MUST apply before the missing-required check, so a `title` or `subtitle` with no text is never an empty part.
- **placeholder-for-unknown-type**: For an element whose type has no adapter, SiteRenderer MUST draw the placeholder `Unknown element "<type>": not in this catalog`.
- **placeholder-for-missing-id**: For an id with no element object in `elements` (including an id in `children` or `root` that is not there), SiteRenderer MUST draw the placeholder `Element "<id>": not in this document`.
- **draw-once**: SiteRenderer MUST draw an id only at its first placement in document order and MUST draw the placeholder `<Name>: drawn twice` at every later placement of an id whose element type has an adapter; an id that is missing or of an unknown type draws its own placeholder at every placement.
- **limit-container-depth**: A container element enclosed by `rules.maxDepth` containers (eight, in the current snapshot) MUST draw the placeholder `<Name>: nested too deep`; a container at the top level or enclosed by fewer MUST draw.
- **shape-error-reason**: When an adapter throws `ElementShapeError`, SiteRenderer MUST draw the placeholder `<Name>: <the error's message>`.
- **contain-adapter-throw**: When an adapter throws any other error, SiteRenderer MUST draw the placeholder `<Name>: could not be drawn`.
- **contain-render-throw**: Each drawn element MUST sit in its own error boundary, so a component that throws while React renders it draws the placeholder `<Name>: could not be drawn` and the rest of the page still draws.
- **retry-boundary-on-props-change**: An element's error boundary MUST leave its failed state when the element's resolved props change, judged by `propsResetKey(props)`: a JSON serialization of the resolved props (a bigint written as `<digits>n`, a value met again written as `[seen]`, and the fixed key `[unserializable]` when serializing throws). A re-render with props that serialize the same MUST NOT reset the boundary, even though `resolveProps` builds a new object each render.
- **draw-children-through-walk**: A container MUST draw its children through the renderer's walk, one depth deeper, so the same defaults, bindings, placeholders and draw-once rule apply to them. An adapter MUST NOT walk the document itself.
- **key-repeated-ids**: SiteRenderer MUST key each placement in a list of ids as `${n}:${id}`, where `n` is how many times that id came before in the list (0 for its first placement), so every key stays unique and no id, valid or not, can take another placement's key.
- **key-accordion-panels**: The accordion adapter MUST give each panel the key and value `${i}:${id}`, where `i` is the panel's position among the children, so a child id listed twice gives two panels with their own keys and open state; the `openFirst` default MUST open the value `0:<first id>`.
- **pass-panel-flag**: SiteRenderer MUST give an element `ctx.panel` true only when its container drew it through `renderChildren` with `panel: true`.
- **adapter-coverage**: `ELEMENT_ADAPTERS` MUST hold one adapter for every type in the catalog snapshot and no other.
- **display-name**: A placeholder MUST name an element by its catalog name, or by the raw type when the catalog does not know it.
- **placeholder-appearance**: SiteElementPlaceholder MUST render a dashed-border box carrying the attribute `data-site-placeholder` and `role="note"`, whose text is `<name>: <reason>`.

### The sinks: links, files and markdown

- **refuse-unsafe-links**: `siteSafeHref` MUST return the link as written when `isSafeLink` accepts it and `undefined` when it refuses it or the value is not a string.
- **resolve-file-refs**: `resolveFileRef` MUST accept only a value `isSafeFileRef` accepts. A `/files/<name>` path MUST resolve through `files`, looked up by the path as written and then by the name after `/files/`; an `https:` URL MUST pass as written.
- **report-missing-and-refused-files**: `resolveFileRef` MUST return `refused: true` for a value the file rule refuses or that is not a string, and `missing: true` for a site file path `files` holds nothing for; in both cases it MUST return no `url`.
- **plain-text-unsafe-markdown**: A markdown string MUST render as markdown only when `markdownFaults` finds nothing; otherwise it MUST render as plain text with its whitespace kept, never as markup.
- **apply-sinks-to-bound-values**: Every adapter MUST route a link, file reference or markdown value through the sinks whether the document wrote it or a binding supplied it.
- **refused-link-as-text**: A link the link rule refuses MUST keep its label as plain text with no `href`.
- **no-src-for-refused-image**: An image whose `src` is refused or not in `files` MUST be drawn with no URL, so the image block shows its unavailable state.
- **file-link-notice**: A file-link whose reference does not resolve MUST show no Download link and MUST show `This file link is not allowed.` when refused or `This file is not available.` when missing.

### The renderer: theme scope

- **apply-theme-when-known**: When `themeKey` is a key of `themes` from `@adh-sdk/themes`, SiteRenderer MUST render a theme style scoped to `[data-site-scope="<scopeId>"]`, so the theme applies only inside the page.
- **skip-theme-when-unknown**: When `themeKey` is null, undefined or not a key of `themes`, SiteRenderer MUST render no theme style and the page MUST take the host page's theme.
- **default-color-mode-system**: SiteRenderer MUST pass `colorMode` to the theme style, defaulting to `system` when it is null or omitted.
- **sanitize-scope-id**: The scope id MUST be derived from React's `useId` with every character outside `A-Za-z0-9_-` removed, so it needs no escaping in a CSS selector.
- **map-site-tones**: `SITE_TONE_TO_FAMILY` MUST map `neutral` to `neutral`, `info` to `blue`, `success` to `success`, `warning` to `orange` and `danger` to `error`.
- **look-up-status-tone**: `siteStatusTone` MUST lower-case the status, look it up first in the caller's extra map (compared case-insensitively), then in `rules.statusPillTones`, and return `neutral` when neither holds it.

### LiveSite

- **live-subscribe**: LiveSite MUST call `useSiteFeed` with its `target` on every render, including `null`.
- **live-skeleton**: While the feed status is `loading`, or the feed has no site, LiveSite MUST render a container with `aria-busy="true"` holding four skeleton blocks.
- **live-gone**: When the feed status is `gone`, LiveSite MUST render the muted note `This site is not available.`, unless its `gone` prop is given.
- **live-gone-slot**: When the feed status is `gone` and the `gone` prop is not `undefined`, LiveSite MUST render that node in place of the default note, with no wrapper and without its `className`, so a host can say more (a sign-in offer, say). Every other state MUST be unchanged by `gone`.
- **live-error**: When the feed status is `error`, LiveSite MUST render a note with `role="alert"` whose text is the feed's `error`, or `This site could not be loaded.` when `error` is null.
- **live-no-page**: When the feed's site `document` is not an object with an array `root` and an object `elements` (`siteDocumentOf` answers null), or its `root` names no id that is a key of `elements`, LiveSite MUST render the muted note `This site has no page yet.`, unless its `noPage` prop is given.
- **live-no-page-slot**: In the states of **live-no-page**, when the `noPage` prop is not `undefined`, LiveSite MUST render that node in place of the default note, with no wrapper and without its `className`.
- **live-render-ready**: When the feed holds a site whose document has that shape and a `root` naming at least one element, LiveSite MUST render SiteRenderer with the document, and the feed's `data`, `logs`, `files`, the site's `themeKey` and `colorMode`, `site` set to the feed site's `title`, `slug` and `description`, its own `renderEmptyPart`, and its own `className`.
- **live-document-draft**: When the `document` prop is given and not null, LiveSite MUST read it, in place of the feed site's own `document`, wherever the stored one is read: the shape check of **live-no-page**, the render of **live-render-ready** and the reads of **live-unfed-slot**. The feed's `data`, `logs`, `files`, theme and site facts MUST stay the site's own, so a layout being edited and not yet saved (the manager's Design topic previews its draft this way) is drawn with the site's live data, and an edit to the prop MUST redraw at once. The prop is read only once the feed holds a site: a skeleton, gone or error feed MUST draw as it does without it. Absent or null, the stored page draws.
- **data-reads**: `siteDataReads(document)` MUST return `{ keys, streams }`, each in page order and each once, over the elements drawn from `document.root` through containers: `keys` holds `siteDataKeyOf` of each top-level prop that is a binding (per **binding-shape**), and `streams` holds `siteLogStreamOf` of each element. `siteDataKeyOf(pointer)` MUST return the pointer's first token, unescaped (`~1` is `/`, `~0` is `~`), or null for a pointer that names no key a push writes: `""` (the whole data), one not starting with `/`, or one whose first token is empty. `siteLogStreamOf(element)` MUST return, for a `log-stream`, its `stream` when written, else the catalog default `main`, as the element itself resolves it, and null for any other element or for a stream that is not non-empty text. `siteReadsData(document)` MUST be true exactly when `keys` or `streams` is non-empty. A host that lists a page's parts MUST use these same rules, so a page that reads data always has a part.
- **live-unfed-slot**: When the feed holds a site whose document has that shape, the page reads data (`siteReadsData`: `siteDataReads` finds at least one data key or log stream, per **data-reads**), nothing has been pushed to what it reads (`data` holds none of the keys in `siteDataReads`'s `keys`, and none of the streams in its `streams` has a line in `logs`; a key it never binds, a line on another stream, or a file MUST NOT count, since none of them feeds a part) and the `unfed` prop is not `undefined`, LiveSite MUST render the skeleton of **live-skeleton** while the page shows a log stream and the feed's `logsLoaded` is false, and otherwise MUST render that node in place of SiteRenderer, with no wrapper and without its `className`, so it never flashes the unfed state, nor the page's empty parts, before the logs are in. It MUST NOT wait on `filesLoaded`. A page with no part that reads data (static text, images, headings only) MUST render SiteRenderer as in **live-render-ready** whatever has been pushed, so its content always draws. Without `unfed`, it MUST render SiteRenderer as in **live-render-ready**.
- **live-class-name**: LiveSite MUST apply its `className` to the skeleton container and to each note.
- **live-separate-entry**: LiveSite MUST be published as the `@adh-sdk/site-renderer/live` entry and MUST NOT be exported from the root entry, so the root stays free of the data layer.
- **skeleton-entry**: The skeleton of **live-skeleton** MUST be `LiveSiteSkeleton` (taking an optional `className`), published as the `@adh-sdk/site-renderer/skeleton` entry, and LiveSite MUST draw that component. The entry MUST import only `@adh-sdk/ui` and MUST NOT open with `'use client'`, so a host's loading fallback, a Server Component included, can draw it without the data layer.

### The catalog snapshot

- **catalog-snapshot-shape**: The snapshot `site-catalog.json` MUST hold `schemaVersion` 1, thirty elements, nine templates and the `rules`, `documentSchema` fields of the backend's catalog.
- **starter-values**: `starterProps(type)` MUST return a fresh object holding the catalog's non-null defaults and then a starter for each required prop the catalog gives no default, each passing that prop's literal schema, so a freshly added element of any kind validates unedited; `starterChildTypes(type)` MUST return as many child types as the container rule's `min`, each the first type its `only` allows, else `description`; `propStarter(type, name)` MUST return a fresh copy of one prop's starter or default; and `withStarterProps(type, props)` MUST fill every absent required prop with its starter, returning the same object when none was absent. An `image`'s `src` and a `file-link`'s `file` MUST have no starter: such an element starts with no file chosen (**no-file-chosen**).
- **catalog-lookups**: `catalogElement` MUST return an element's catalog entry or `undefined` for an unknown type, and `elementName` MUST return its display name or `undefined`.
- **catalog-never-hand-edited**: A host or developer MUST NOT edit `site-catalog.json` or the synced `safety.ts`; both change only by running the sync tool.
- **safety-verbatim-copy**: The synced `src/catalog/safety.ts` MUST be the backend's `safety.ts` byte for byte, preceded by a header comment naming the source path, the git ref and the last commit at that ref that changed `safety.ts` (not the ref's tip).
- **catalog-bundled**: The published build MUST bundle the JSON snapshot and keep only `react`, `react-dom` and the `@adh-sdk/` packages external.
- **client-directive**: `renderer.tsx` and `live-site.tsx` MUST open with the `'use client'` directive, above their doc comments, and the `tsup` build MUST keep it on every output that includes them, through `preserveDirectivesPlugin` from `esbuild-plugin-preserve-directives` (directives `use client` and `use server`), since esbuild drops directives when it bundles.

### The sync tool (Python)

- **sync-requires-checkout**: The tool MUST require the adhbackend checkout as a positional argument, derive no path, and exit 2 when it is not a directory or has no `tsx` at `src/adh/node_modules/.bin/tsx` inside it.
- **sync-reads-at-ref**: The tool MUST read the seven backend files (`catalog.ts`, `elements.ts`, `jsonSchema.ts`, `props.ts`, `safety.ts`, `templates.ts`, `validate.ts`) from the backend's `src/adh/src/lib/sites/document/` with `git show` at the ref (default `origin/main`), never switching the checkout, and MUST refuse an empty ref.
- **sync-runs-backend-catalog**: The tool MUST produce `site-catalog.json` by running the backend's own `siteCatalog()` with the checkout's `tsx` over a temporary copy of those files and writing `JSON.stringify(siteCatalog(), null, 2)` plus one trailing newline, and MUST exit 2 when `tsx` prints nothing.
- **sync-writes-two-files**: Without `--check`, the tool MUST write `src/catalog/site-catalog.json` and `src/catalog/safety.ts`, only those whose content differs, print `wrote: <path>` for each and `up to date` when none differs.
- **sync-check-mode**: With `--check`, the tool MUST write nothing, print `would change: <path>` for each file that differs or is missing, exit 1 when any would change and exit 0 with no output when none would.
- **sync-stamp-last-change**: The tool MUST stamp the `safety.ts` header with `git log -1 --format=%H <ref> -- src/adh/src/lib/sites/document/safety.ts`, so `--check` reports no drift when the backend ref advances without changing `safety.ts`, and MUST fail with exit 2 when no commit at the ref touches that file.
- **sync-error-exit**: When a git or `tsx` command fails, the tool MUST print `sync_site_catalog: <command> failed (<exit code>): <its stderr>` to stderr and exit 2.
- **sync-stdlib-only**: The tool MUST need only the Python standard library.

