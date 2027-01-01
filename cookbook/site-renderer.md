---
id: 0f0539e6-bc57-4eab-a3ff-ce3e8b35bdaf
title: "Site Renderer"
type: ingredient
version: 1.9.3
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Draws an ADH Sites document with its data, logs and files; bindings, placeholders, link and file sinks, theme scope, LiveSite, and the synced catalog."
platforms:
  - typescript
  - web
  - python
tags:
  - site
  - renderer
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Site Renderer

## Overview

`@adh-sdk/site-renderer` draws an ADH Sites page. A site is a JSON document: a `root` list of element ids and an `elements` map from id to an element (`type`, `props`, and `children` ids on containers). The package turns that document, plus the data the site holds, its log streams and its uploaded files, into a React page. It has three parts.

- **The renderer** (`SiteRenderer`, the root entry): a pure draw. It fetches nothing and does no auth. It walks `root` in order, gives each element the catalog's default props, resolves bindings against the data, and hands the element to its adapter. An element it cannot draw becomes a named placeholder, so the rest of the page still draws.
- **LiveSite** (the `@adh-sdk/site-renderer/live` entry): the one part that fetches. It joins the data layer's `useSiteFeed` to `SiteRenderer` and adds the loading, gone, error and empty states.
- **The skeleton** (`LiveSiteSkeleton`, the `@adh-sdk/site-renderer/skeleton` entry): the rows LiveSite draws while it loads, on their own entry that imports only `@adh-sdk/ui`, so a host's loading fallback draws the same rows without pulling in the data layer.
- **The catalog snapshot**: a tracked copy of the backend's site catalog (thirty-one element types, nine templates, the document rules) and a verbatim copy of the backend's link and markdown safety rules, both written by a Python tool, `tools/sync_site_catalog.py`, and never edited by hand.

The backend validates a document's literals when the document is saved, but it never sees data pushed later. The renderer therefore applies the same link, file and markdown rules to every value it draws, literal or bound, using the backend's own functions from the synced copy.

The package also exports the helpers a host needs around the renderer: `isBinding`, `resolvePointer`, `siteDocumentOf` (a stored document read as a site document, or null), `siteReadsData` (whether a page reads data), `siteDataReads` (the data keys and log streams it reads), `siteAwaitedReads` (the same, less keys bound only beside a `$literal`: what LiveSite's unfed gate waits on), `siteDataKeyOf` and `siteLogStreamOf`, `bindingLiteral` and `siteBinding` (**binding-shape**), `isUnfed` (**literal-fallback**), the starter helpers (**starter-values**), `SITE_FILE_PROPS`, `SITE_FILE_LIST_PROPS`, `siteFileName`, the catalog lookups, the safety functions, `SITE_TONE_TO_FAMILY`, `siteStatusTone`, `ELEMENT_ADAPTERS`, `ElementShapeError`, `SiteMarkdownText` and `SiteElementPlaceholder`.

## Behavioral Requirements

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
- **literal-fallback**: When a binding carries a `$literal` and resolves to `undefined`, `null` or `""` (`isUnfed`, exported so an editor starts from the value the page draws), SiteRenderer MUST set the prop to that literal, so the value the page was written with shows until data arrives; any other resolved value replaces it.
- **keep-default-when-unresolved**: When a binding with no `$literal` resolves to `undefined`, SiteRenderer MUST leave the prop as the default put there (or absent when there is none).
- **null-data-replaces-default**: When a binding with no `$literal` resolves to `null`, SiteRenderer MUST set the prop to `null`, replacing the default; only `undefined` leaves the default in place.
- **resolve-json-pointer**: `resolvePointer` MUST follow RFC 6901: the empty pointer is all of `data`; a pointer not starting with `/` resolves to `undefined`; each token is unescaped (`~1` to `/`, then `~0` to `~`); an object is walked by its own keys and an array by a decimal index with no leading zero; a missing key or an index at or past the length resolves to `undefined`.
- **ignore-non-object-props**: When an element's `props` is not a plain object (absent, an array, a string), SiteRenderer MUST use only the catalog defaults.

### The renderer: elements and placeholders

- **empty-part-for-missing-required**: When a prop the catalog marks required, or the element's file prop (`SITE_FILE_PROPS`: an `image`'s `src`, a `file-link`'s `file`), is still `undefined` after defaults and bindings, the element is an empty part. SiteRenderer MUST draw `renderEmptyPart(part)` in its place, inside the element's error boundary (**contain-render-throw**), when the host passed one, and nothing at all when it did not, so a visitor never sees a hole. `part` MUST hold the element's `id`, `type`, catalog `name`, the names of its missing required props (`missing`) and the JSON Pointers those props are bound to (`pointers`, empty when a missing prop is not bound).
- **no-file-chosen**: When the missing prop is the element's file prop and the document neither wrote nor bound it, `part` MUST also hold `noFile: true`, so a host can say no file was chosen rather than that data is awaited. A bound file prop with no data MUST NOT be marked `noFile`.
- **no-files-listed**: An element whose file list prop (`SITE_FILE_LIST_PROPS`: a `file-list`'s `files`) holds an empty array after defaults is an empty part too: SiteRenderer MUST draw `renderEmptyPart(part)` in its place, inside the element's error boundary, when the host passed one, and nothing at all when it did not, so a visitor sees nothing. `part` MUST hold the element's `id`, `type`, catalog `name`, `missing: ["files"]`, `pointers: []` (the prop is never bindable) and `noFiles: true`, so a host can say the list holds no files yet. This check MUST come after the missing-required check and before the adapter.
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
- **file-name-whole**: The name a file reference shows and downloads under MUST be, for a site file path, everything after the last `/` of the part after `/files/` (`siteFileName`), whole: a name holding `?`, `#`, `%` or `&` is never cut there, since a site file's name is never part of a URL. Only an `https:` URL MUST have its query and fragment cut before its last path segment is taken. A file-link with no `label` MUST show that name, and its Download anchor MUST carry it as `download=<name>`; LiveSite's `onFileOpen` MUST save a fetched file under `siteFileName` of its path.
- **file-list-adapter**: The `file-list` adapter MUST draw its `title`, when it has one, as a section label, then a `LinkList` with one row per entry of `files` in order: the file's name (**file-name-whole**) as the link, kind `file`, and its size under it (`formatBytes` of `ctx.fileSizes[fileId]`, and no size when `fileSizes` holds none for the file). When the host gave `onFileOpen`, a row MUST hand the click to it with the file's id (the LinkList row's `onOpen`); otherwise a row with a URL MUST be an anchor to that URL with `download=<name>`. An entry the file rule refuses (a `/files/<name>` path is the only kind it lists), one the site holds no file for, or one with no way to reach its bytes MUST be left out, never drawn as a broken link; with no row left the element MUST draw nothing.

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
- **live-render-ready**: When the feed holds a site whose document has that shape and a `root` naming at least one element, LiveSite MUST render SiteRenderer with the document, and the feed's `data`, `logs`, `files` (as `fileIds`, path to id, and `fileSizes`, each file's `sizeBytes` by id), the site's `themeKey` and `colorMode`, `site` set to the feed site's `title`, `slug` and `description`, its own `renderEmptyPart`, and its own `className`.
- **live-document-draft**: When the `document` prop is given and not null, LiveSite MUST read it, in place of the feed site's own `document`, wherever the stored one is read: the shape check of **live-no-page**, the render of **live-render-ready** and the reads of **live-unfed-slot**. The feed's `data`, `logs`, `files`, theme and site facts MUST stay the site's own, so a layout being edited and not yet saved (the manager's Design topic previews its draft this way) is drawn with the site's live data, and an edit to the prop MUST redraw at once. The prop is read only once the feed holds a site: a skeleton, gone or error feed MUST draw as it does without it. Absent or null, the stored page draws.
- **data-reads**: `siteDataReads(document)` MUST return `{ keys, streams }`, each in page order and each once, over the elements drawn from `document.root` through containers: `keys` holds `siteDataKeyOf` of each top-level prop that is a binding (per **binding-shape**), and `streams` holds `siteLogStreamOf` of each element. `siteDataKeyOf(pointer)` MUST return the pointer's first token, unescaped (`~1` is `/`, `~0` is `~`), or null for a pointer that names no key a push writes: `""` (the whole data), one not starting with `/`, or one whose first token is empty. `siteLogStreamOf(element)` MUST return, for a `log-stream`, its `stream` when written, else the catalog default `main`, as the element itself resolves it, and null for any other element or for a stream that is not non-empty text. `siteReadsData(document)` MUST be true exactly when `keys` or `streams` is non-empty. `siteAwaitedReads(document)` MUST return the same as `siteDataReads` except that a binding carrying a `$literal` adds no key; a key also bound without a literal still counts (vector site-renderer-100). It is what LiveSite's unfed gate reads (**live-unfed-slot**); `siteDataReads` keeps every bound key for the hosts that list a page's parts. A host that lists a page's parts MUST use these same rules, so a page that reads data always has a part.
- **live-unfed-slot**: When the feed holds a site whose document has that shape, the page waits on data (`siteAwaitedReads` finds at least one data key or log stream, per **data-reads**; a binding that carries a `$literal` MUST NOT count, since its typed text draws without data, so a page whose every bound key is covered by a literal draws its typed text and never the `unfed` node — vector site-renderer-098), nothing has been pushed to anything it reads (`data` holds none of the keys in `siteDataReads`'s `keys`, a key bound beside a `$literal` included, and none of the streams in its `streams` has a line in `logs`, so a push to a literal-covered key counts as fed even while another part waits — vector site-renderer-099; a key it never binds, a line on another stream, or a file MUST NOT count, since none of them feeds a part) and the `unfed` prop is not `undefined`, LiveSite MUST render the skeleton of **live-skeleton** while the page shows a log stream and the feed's `logsLoaded` is false, and otherwise MUST render that node in place of SiteRenderer, with no wrapper and without its `className`, so it never flashes the unfed state, nor the page's empty parts, before the logs are in. It MUST NOT wait on `filesLoaded`. A page with no part that reads data (static text, images, headings only) MUST render SiteRenderer as in **live-render-ready** whatever has been pushed, so its content always draws. Without `unfed`, it MUST render SiteRenderer as in **live-render-ready**.
- **live-class-name**: LiveSite MUST apply its `className` to the skeleton container and to each note.
- **live-separate-entry**: LiveSite MUST be published as the `@adh-sdk/site-renderer/live` entry and MUST NOT be exported from the root entry, so the root stays free of the data layer.
- **skeleton-entry**: The skeleton of **live-skeleton** MUST be `LiveSiteSkeleton` (taking an optional `className`), published as the `@adh-sdk/site-renderer/skeleton` entry, and LiveSite MUST draw that component. The entry MUST import only `@adh-sdk/ui` and MUST NOT open with `'use client'`, so a host's loading fallback, a Server Component included, can draw it without the data layer.

### The catalog snapshot

- **catalog-snapshot-shape**: The snapshot `site-catalog.json` MUST hold `schemaVersion` 1, thirty-one elements (`file-list` among them, right after `link-list`, its `files` an array with no `maxItems`, so a file list holds any number of the site's files), nine templates and the `rules`, `documentSchema` fields of the backend's catalog.
- **starter-values**: `starterProps(type)` MUST return a fresh object holding the catalog's non-null defaults and then a starter for each required prop the catalog gives no default, each passing that prop's literal schema, so a freshly added element of any kind validates unedited; `starterChildTypes(type)` MUST return as many child types as the container rule's `min`, each the first type its `only` allows, else `description`; `propStarter(type, name)` MUST return a fresh copy of one prop's starter or default; and `withStarterProps(type, props)` MUST fill every absent required prop with its starter, returning the same object when none was absent. An `image`'s `src` and a `file-link`'s `file` MUST have no starter: such an element starts with no file chosen (**no-file-chosen**). A `file-list`'s `files` MUST start as an empty array, so a fresh file list is an empty part (**no-files-listed**) until a file is added.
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

## Appearance

The renderer owns the page frame, the placeholder and the LiveSite states; each element's own look comes from the shared `@adh-sdk/ui` components its adapter wraps. Classes are the Tailwind utilities of the package's token set (`apt-*`).

- **Page scope container**: a `div` with `data-site-scope="<scopeId>"`, `flex flex-col gap-4 text-apt-text`, plus the caller's `className`.
- **Theme style**: a scoped `<style>` from `ThemeStyle`, rendered only for a known `themeKey`, as a sibling before the container.
- **Placeholder**: `rounded-lg border border-dashed border-apt-border px-3 py-2 text-xs text-apt-text-muted`; text `<name>: <reason>`.
- **LiveSite loading skeleton**: `flex flex-col gap-3`; blocks `h-7 w-1/3`, `h-4 w-2/3`, `h-24 w-full`, `h-24 w-full`.
- **LiveSite note**: a `p` with `m-0 text-sm`; `text-apt-text-muted`, or `text-apt-red` for the error note.
- **Adapters, text group**: `title` is an `h1` (`1.4rem`, bold); `subtitle` and `description` are muted paragraphs; `heading` is an `h2`, `h3` or `h4` with a bottom border; `markdown`, `callout`, `code`, `list` and `divider` wrap the shared Callout, CodeSnippet and Separator components or plain `ul`, `ol`.
- **Adapters, media group**: `image` wraps ImageFigure; `file-link` is a bordered row with a file icon, label, optional detail and an outline `Download` button; `link-list` wraps LinkList with an optional section label; `file-list` is an optional section label over a LinkList of file rows, each the file's name as the link with its size muted under it.
- **Adapters, data group**: `stat-tile` is a bordered tile (uppercase label, `1.35rem` bold value, dim detail); `table`, `key-value`, `badge`, `timeline` and `chart` wrap DataTable, KeyValueList, Badge, EventTimeline and SimpleChart.
- **Adapters, status group**: `progress-bar` shows a count and a percent over a Progress bar that turns green when complete; `checklist` and `phase-card` show one glyph per status (done, active, failed, pending, skipped); `status-pill`, `log-stream`, `steps` and `alert` wrap StatusTag, LogTail, StepTrack and Alert.
- **Adapters, layout group**: `card`, `section`, `columns` and `accordion` are containers that draw their children through the walk; `footer` is not a container (the catalog gives it no children) and draws its text and links.

## States

| State | Appearance change |
|-------|------------------|
| Drawn element | The adapter's output, inside its own error boundary |
| Missing required prop (an empty part) | The host's `renderEmptyPart(part)` in its place; nothing when the host passes none |
| Title or subtitle with no text | The site's title; the site's description, or nothing when it has none |
| Wrong-shaped prop | Placeholder `<Name>: <reason>` from `ElementShapeError` |
| Adapter or component threw | Placeholder `<Name>: could not be drawn`; `console.error` records the error |
| Unknown type | Placeholder `Unknown element "<type>": not in this catalog` |
| Missing id | Placeholder `Element "<id>": not in this document` |
| Id placed twice | First placement draws; later ones draw `<Name>: drawn twice` |
| Container too deep | Placeholder `<Name>: nested too deep` |
| Known theme key | Scoped theme style applies inside the page |
| Unknown or null theme key | No theme style; the host page's theme shows |
| LiveSite loading | Four skeleton blocks, `aria-busy="true"` |
| LiveSite gone | Muted note `This site is not available.`, or the host's `gone` node when given |
| LiveSite error | Red alert note with the feed's error text |
| LiveSite no page | Muted note `This site has no page yet.`, or the host's `noPage` node when given |
| LiveSite unfed | The host's `unfed` node when given, after the skeleton while the logs load for a page that shows a log stream; otherwise the page, its empty parts drawn by `renderEmptyPart` or not at all |
| LiveSite ready | SiteRenderer output; redrawn as the feed's data, logs and files change |

Not applicable: pressed, focused and disabled states. The renderer and the placeholder have no control of their own; interactive parts (links, the Download button, accordion triggers) belong to the shared UI components the adapters wrap.

## Accessibility

- **Placeholder role**: SiteElementPlaceholder has `role="note"`, so the reason an element is missing is announced as a note.
- **Loading state**: The LiveSite skeleton container has `aria-busy="true"`.
- **Error state**: The LiveSite error note has `role="alert"`; the other notes carry no role.
- **Heading levels**: `title` renders an `h1`; `heading` renders an `h2`, `h3` or `h4` by its `level` prop (default 2) and throws `ElementShapeError` for any other level.
- **Image alternative text**: `image` requires `alt` (`requireString`); a missing `alt` draws the placeholder instead of an unlabelled image.
- **Table and progress names**: `table` passes the column labels as the table's `aria-label`; `progress-bar` passes its count text as the Progress `aria-label`.
- **Checklist status without color**: each checklist row has a glyph, a screen-reader-only `<status>: ` prefix and a `data-status` attribute, so status is not carried by color alone.
- **Decorative icons**: the file icon, the download arrow and the alert icons are `aria-hidden`.
- **Keyboard**: The renderer adds no focusable element of its own; keyboard behavior of links, the Download link and accordion triggers comes from the shared components and the anchors the adapters render.
- **token-contrast**: NEEDS REVIEW: Not implemented in source. The source sets muted and dim text with the `text-apt-text-muted` and `text-apt-text-dim` tokens at `text-xs` and smaller sizes (placeholder, detail lines, footer) but does not check them against the 4.5:1 WCAG 2.1 AA ratio for any theme; a contrast audit of those tokens in each shipped theme would settle it.

## Conformance Test Vectors

Vectors name the Vitest test (`file` > test title) or the Python `unittest` method they derive from. A vector marked "source" derives from the named function, not a test. Every vector the adh-sites-ui redesign planned in 1.3.0 is built and tested as of 1.4.0.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| site-renderer-001 | resolve-top-level-bindings, resolve-json-pointer | `renderer.test.tsx` > "resolves a binding, unescaping ~1 in a key": heading text bound to `/run/a~1b`, data `{ run: { 'a/b': 'Bound heading' } }` | The text `Bound heading` is on the page |
| site-renderer-002 | keep-default-when-unresolved, apply-catalog-defaults | `renderer.test.tsx` > "leaves the default in place when a binding resolves to nothing": progress-bar `{ done: 3, total: 4 }`, `showPercent` bound to `/nowhere`, data `{}` | `75%` is shown (the catalog default `showPercent` true applies) |
| site-renderer-003 | placeholder-for-unknown-type, display-name | `renderer.test.tsx` > "names an unknown type, draws nothing for a missing required prop...": root `a` of type `gauge` | A placeholder whose text includes `Unknown element "gauge"` |
| site-renderer-004 | empty-part-for-missing-required, no-waiting-placeholder | `renderer.test.tsx` > "names an unknown type, draws nothing for a missing required prop...": the same test's chart whose `labels` and `series` are bound to missing data, no `renderEmptyPart` | Nothing is drawn in the chart's place; no `data-site-placeholder` and no text `waiting for data` |
| site-renderer-005 | contain-adapter-throw, draw-root-in-order | Same test: a heading `Still here` beside the `gauge` and chart | `Still here` still draws |
| site-renderer-006 | shape-error-reason | `renderer.test.tsx` > "shows the reason of a value of the wrong shape": progress-bar `progress` bound to the string `most of it` | The placeholder `Progress bar: progress must be an object` |
| site-renderer-007 | contain-adapter-throw | `renderer.test.tsx` > "contains an adapter that throws...": the `divider` adapter throws `Error('adapter exploded')` | The placeholder `Divider: could not be drawn`; `Between them` still draws |
| site-renderer-008 | contain-render-throw | Same test: the `code` adapter returns a component that throws while rendering | The placeholder `Code: could not be drawn`; the rest still draws |
| site-renderer-009 | draw-once, key-repeated-ids | `renderer.test.tsx` > "draws an id placed twice once...": root `['h', 'h', 'ghost']` | `Once only` appears once; the placeholder `Heading: drawn twice` is drawn |
| site-renderer-010 | placeholder-for-missing-id | Same test | A placeholder whose text includes `"ghost"` |
| site-renderer-011 | draw-children-through-walk | `renderer.test.tsx` > "draws a container's children through the same walk": card with child `inner` bound to `/inner` | `Outer` and the bound `Inner heading` both appear |
| site-renderer-012 | apply-theme-when-known | `renderer.test.tsx` > "renders a scoped <style> for a known themeKey, and none for an unknown one": known key, `colorMode="dark"` | A `data-site-scope` value exists; one `style` holds `@scope ([data-site-scope="<scope>"])` |
| site-renderer-013 | skip-theme-when-unknown | Same test: `themeKey="no-such-theme"` | No `style` element |
| site-renderer-014 | apply-sinks-to-bound-values, refused-link-as-text, refuse-unsafe-links | `renderer.test.tsx` > "renders no href for a bound link of javascript:x": link-list bound to `[{ label: 'Run it', url: 'javascript:x' }]` | `Run it` shows; the page has no `href` attribute |
| site-renderer-015 | refused-link-as-text | `elements.test.tsx` > "renders a refused link-list link as text, with no href": url `javascript:alert(1)` | `Click me` is text; its closest anchor is null |
| site-renderer-016 | plain-text-unsafe-markdown | `elements.test.tsx` > "renders markdown holding raw HTML as plain text": content `<img src=x onerror=1>` | No `img` element; the markdown renderer is not used; the literal text shows |
| site-renderer-017 | plain-text-unsafe-markdown | `elements.test.tsx` > "renders safe markdown through the markdown renderer": `Some *text*` | The markdown renderer receives `Some *text*` |
| site-renderer-018 | file-link-notice, report-missing-and-refused-files | `elements.test.tsx` > "draws a file-link to an unknown site file without a Download link": file `/files/gone.pdf` | `gone.pdf` shows; no `Download` text |
| site-renderer-019 | adapter-coverage | `elements.test.tsx` > "covers exactly the catalog types" | The sorted `ELEMENT_ADAPTERS` keys equal the sorted catalog types, thirty-one of them |
| site-renderer-020 | adapter-coverage | `elements.test.tsx` > "draws <type> from its sample props", once per catalog type | Each adapter returns output with a first child |
| site-renderer-021 | shape-error-reason | `elements.test.tsx` > "throws ElementShapeError for table rows given a string": rows `'not rows'` | The table adapter throws `ElementShapeError` |
| site-renderer-022 | placeholder-appearance | `elements.test.tsx` > "SiteElementPlaceholder names the element and the reason": name `Chart`, reason `could not be drawn` | The text `Chart: could not be drawn` and an element with `data-site-placeholder` |
| site-renderer-023 | refuse-unsafe-links | `sinks.test.ts` > "siteSafeHref refuses javascript: links": `javascript:alert(1)` and ` java\tscript:alert(1)` | Both return `undefined` |
| site-renderer-024 | refuse-unsafe-links | `sinks.test.ts` > "passes allowed links as written": `https://example.com/a`, `#top`, `42` | The first two return as written; `42` returns `undefined` |
| site-renderer-025 | resolve-file-refs | `sinks.test.ts` > "maps a /files/ path through files": `/files/a.png` with that key in `files` | `{ url: 'https://bucket.example/a.png?sig=1', refused: false, missing: false }` |
| site-renderer-026 | resolve-file-refs | `sinks.test.ts` > "maps a /files/ path by its name too": `files` keyed `a.png` | The `url` is that entry's URL |
| site-renderer-027 | report-missing-and-refused-files | `sinks.test.ts` > "refuses /files/../x" | `{ refused: true, missing: false }` |
| site-renderer-028 | report-missing-and-refused-files | `sinks.test.ts` > "reports a file the site does not hold as missing": `/files/b.png` | `{ refused: false, missing: true }` |
| site-renderer-029 | resolve-file-refs, report-missing-and-refused-files | `sinks.test.ts` > "passes an https URL as is, and refuses other schemes" | `https://cdn.example/x.png` returns as the `url`; `data:image/png;base64,AAAA` has `refused` true |
| site-renderer-030 | plain-text-unsafe-markdown | `sinks.test.ts` > "finds markdown holding <script> unsafe" and "finds plain markdown safe" | `markdownIsSafe` is false for `Hello <script>alert(1)</script>` and true for a heading, a safe link and an inline code span holding a tag |
| site-renderer-031 | binding-shape | `catalog.test.ts` > "is a binding only as an object holding $data as a string and at most a $literal beside it", "reads and writes the literal a binding carries" and "keeps a binding with a literal through a save and load as JSON (2.5.7)" | `{ $data: '/a' }` and `{ $data: '/a', $literal: 'x' }` true; `{ $data: 1 }`, `{ $data: '/a', extra: 1 }`, an array and `null` false; the literal reads back, `siteBinding` leaves out an undefined literal, and a JSON round trip keeps it |
| site-renderer-032 | resolve-json-pointer | `catalog.test.ts` > "resolves a pointer through objects and arrays, unescaping ~1 and ~0" | `/a~1b/c~0d/1` gives 20; `''` gives `data`; index 2, a missing key and `no-slash` give `undefined` |
| site-renderer-033 | catalog-snapshot-shape | `catalog.test.ts` > "holds 31 elements, 9 templates and schema version 1" | `schemaVersion` 1; thirty-one elements; nine templates |
| site-renderer-034 | skip-null-defaults, apply-catalog-defaults | `catalog.test.ts` > "gives each prop its default, skipping null defaults": `propDefaults('log-stream')`, `propDefaults('gauge')` | The first holds `stream: 'main'` and no `title`; the second is `{}` |
| site-renderer-035 | catalog-lookups | `catalog.test.ts` > "looks elements up by type" | `chart` has type `chart` and name `Chart`; `gauge` is `undefined` |
| site-renderer-036 | look-up-status-tone | `catalog.test.ts` > "maps failed to danger in the status-pill tones" | `siteStatusTone('FAILED')` is `danger`; `('Shipping', { shipping: 'info' })` is `info`; `'unheard-of'` is `neutral` |
| site-renderer-037 | map-site-tones | `catalog.test.ts` > "maps every site tone to a family tone" | The map equals the five pairs listed in the requirement |
| site-renderer-038 | live-skeleton, live-subscribe | `live.test.tsx` > "shows skeletons while loading": status `loading`, a visitor target | At least one skeleton element; `useSiteFeed` called with the target |
| site-renderer-039 | live-gone | `live.test.tsx` > "says the site is not available when gone" | `This site is not available.` |
| site-renderer-040 | live-error | `live.test.tsx` > "shows the error message on error": error `The hub could not be reached.` | The `alert` role element has that text |
| site-renderer-041 | live-render-ready, scope-container | `live.test.tsx` > "draws the site with the feed's data when ready": heading bound to `/headline`, data `{ headline: 'Live headline' }` | `Live headline` shows and a `data-site-scope` container exists |
| site-renderer-042 | live-no-page, live-no-page-slot | `live.test.tsx` > "draws the noPage slot for a page with nothing to draw": feed ready, site `document` `{ schemaVersion: 1, root: [], elements: {} }`; then the same with `noPage={<p>Add a layout</p>}`; source (`siteDocumentOf`) for a `document` that is `null` or lacks an array `root` | The note `This site has no page yet.`; then `Add a layout` and no default note |
| site-renderer-043 | live-error | Source: status `error` with `error: null` | The alert text `This site could not be loaded.` |
| site-renderer-044 | tolerate-malformed-document, default-empty-inputs | Source: `document` `{ schemaVersion: 1, root: 'x', elements: null }`, no `data`, `logs` or `files` | An empty scope container; no throw |
| site-renderer-045 | limit-container-depth | Source: nine nested `card` elements, each the child of the last | The ninth (enclosed by eight) draws `Card: nested too deep`; the first eight draw |
| site-renderer-046 | null-data-replaces-default | Source (`resolveProps`): heading `text` bound to a pointer holding `null` | The prop is `null`, not the default; the adapter throws and the placeholder `Heading: text must be text` shows |
| site-renderer-047 | ignore-non-object-props | Source: element `{ type: 'divider', props: [] }` | The divider draws from defaults only |
| site-renderer-048 | merge-class-name | Source: `className="wide"` | The scope container's class list ends with `wide` |
| site-renderer-049 | retry-boundary-on-props-change | Source (`SiteElementBoundary`, `propsResetKey`): a boundary in its failed state receives a different `propsResetKey` string | It draws its children again; a re-render whose resolved props serialize the same leaves it failed |
| site-renderer-050 | pass-panel-flag | Source (`accordion` adapter): `renderChildren([id], { panel: true })` | The child's adapter sees `ctx.panel` true; a `section` child then draws only its body |
| site-renderer-051 | no-src-for-refused-image | Source (`image` adapter): `src` of `javascript:x` | `ImageFigure` receives no `src` |
| site-renderer-052 | fetch-nothing, live-separate-entry | `package.json` exports: `.` and `./live` | `LiveSite` is only in `./live`; `src/index.ts` exports no `LiveSite` and imports no `@adh-sdk/data` |
| site-renderer-053 | live-class-name | Source: `className="x"`, status `gone` | The note's class list includes `x` |
| site-renderer-054 | catalog-bundled | `tsup.config.ts` | `external` is `react`, `react-dom` and `/^@adh-sdk\//`; the JSON is bundled |
| site-renderer-055 | sync-requires-checkout | `test_sync_site_catalog.py` > `ArgumentTests.test_checkout_is_required` | `parse_args([])` exits with code 2 |
| site-renderer-056 | sync-requires-checkout | `ArgumentTests.test_missing_checkout_exits_2` | Exit 2; stderr contains `not a directory` |
| site-renderer-057 | sync-reads-at-ref | `ArgumentTests.test_ref_defaults_to_origin_main` and `test_empty_ref_is_refused` | Default ref `origin/main` and `check` false; a ref of one space exits 2 |
| site-renderer-058 | safety-verbatim-copy | `HeaderTests.test_header_names_source_ref_and_commit` | The header names the source path, the quoted ref and the commit, says `never edit it by hand`, starts with `/**` and ends with ` */` |
| site-renderer-059 | sync-writes-two-files, sync-runs-backend-catalog | `SyncTests.test_writes_both_files` | Exit 0; the JSON file is the tool output plus one newline; `safety.ts` is the header followed by the source; stdout has `wrote:` |
| site-renderer-060 | sync-reads-at-ref | `SyncTests.test_reads_every_source_at_the_ref` with `--ref abc123` | One `git show` for each of the seven files, at `abc123:src/adh/src/lib/sites/document/<name>` |
| site-renderer-061 | sync-check-mode | `SyncTests.test_check_reports_a_changed_file_and_writes_nothing` | Exit 1; stdout has `would change: src/catalog/site-catalog.json` and not `safety.ts`; the file is unchanged |
| site-renderer-062 | sync-check-mode | `SyncTests.test_check_passes_when_up_to_date` | Exit 0; empty stdout |
| site-renderer-063 | sync-check-mode | `SyncTests.test_check_reports_missing_files` | Exit 1; both files are named; neither file is created |
| site-renderer-064 | sync-error-exit | `SyncTests.test_failed_command_exits_2`: every command returns 128 with `fatal: bad ref` | Exit 2; stderr contains `fatal: bad ref` |
| site-renderer-065 | sync-runs-backend-catalog | Source (`build_outputs`): `tsx` prints only whitespace | Exit 2; stderr `sync_site_catalog: tsx printed no catalog` |
| site-renderer-066 | live-skeleton | Source (`LiveSite`): status `loading` while `feed.site` is set | The skeleton, not the page (the `loading` test above covers a null site) |
| site-renderer-067 | default-color-mode-system, sanitize-scope-id | Source (`SiteRenderer`): a known `themeKey` with `colorMode` null or omitted | `ThemeStyle` receives `colorMode` `system`; its scope is `useId` with every character outside `A-Za-z0-9_-` removed |
| site-renderer-068 | client-directive | Source: `renderer.tsx`, `live-site.tsx`, `tsup.config.ts` | Both files' first line is `'use client';`; `esbuildPlugins` holds `preserveDirectivesPlugin` with directives `use client` and `use server` |
| site-renderer-069 | key-repeated-ids | Source (`keyed`): ids `['h', 'h', 'x']` | Keys `0:h`, `1:h`, `0:x` |
| site-renderer-070 | key-accordion-panels | Source (`accordion` adapter): children `['a', 'a']`, `openFirst` true | Panel keys and values `0:a`, `1:a`; `defaultValue` is `['0:a']` |
| site-renderer-071 | sync-stamp-last-change, safety-verbatim-copy | Source (`resolve_commit`, `safety_header`): ref `origin/main` | The commit comes from `git log -1 --format=%H origin/main -- src/adh/src/lib/sites/document/safety.ts`; the header reads `... at \`origin/main\`, last changed in <commit>.` |
| site-renderer-072 | live-gone-slot | `live.test.tsx` > "draws the host's gone slot instead of the default note": status `gone`, `gone={<p>Ask the owner for access.</p>}` | `Ask the owner for access.` shows; `This site is not available.` does not |
| site-renderer-073 | empty-part-for-missing-required | `renderer.test.tsx` > "draws the host's empty part in place of an element whose required props have no value": a chart whose `labels` is bound to `/sales/labels` and `series` to `/sales/series`, data `{}`, `renderEmptyPart` returning `<p>{part.name} empty</p>` | `Chart empty` is drawn in the chart's place; the part passed has `type` `chart`, `missing` `['labels', 'series']`, `pointers` `['/sales/labels', '/sales/series']` |
| site-renderer-074 | title-falls-back-to-site-title, fallback-before-required-check | `renderer.test.tsx` > "draws the site title for a title with no text, never a placeholder" and "draws the slug when the site title is blank": a `title` element with no `text`, `site` `{ title: 'Release board' }` | An `h1` reading `Release board`; no placeholder and no empty part; with `site` `{ title: '', slug: 'release-board' }`, an `h1` reading `release-board` |
| site-renderer-075 | title-falls-back-to-site-title | `renderer.test.tsx` > "draws nothing for a title of only spaces and no site": a `title` element with `text` `'  '`, no `site` | Nothing is drawn |
| site-renderer-076 | subtitle-falls-back-to-description | `renderer.test.tsx` > "draws the description for a subtitle with no text, and nothing when it is null": a `subtitle` element with no `text`, `site` `{ title: 'Release board', description: 'What ships this week' }`, then the same with `description` null | `What ships this week` as a muted paragraph; then nothing |
| site-renderer-077 | live-unfed-slot | `live.test.tsx` > "draws the unfed slot for a page that reads data when nothing is pushed": LiveSite, feed ready with a page holding a chart bound to `/sales`, `data` `{}`, `logs` `{}`, `files` `{}`, `unfed={<p>Nothing yet</p>}` | `Nothing yet` shows and no SiteRenderer scope; with its `sales` key pushed the page draws instead; a page whose only element is a `heading` with literal text draws that heading, never `Nothing yet` |
| site-renderer-078 | live-render-ready | `live.test.tsx` > "gives the renderer the feed site, so the heading is the site title" covers `site`, and "passes its renderEmptyPart to the renderer" the `renderEmptyPart` half: LiveSite, feed ready, site `{ title: 'Board', slug: 'board', description: null }`, a `renderEmptyPart` | SiteRenderer receives `site` `{ title: 'Board', slug: 'board', description: null }` (a `title` with no text draws `Board`) and the same `renderEmptyPart` |
| site-renderer-079 | live-unfed-slot | `live.test.tsx` > "keeps the skeleton, not the unfed slot, until the logs are in for a page that shows a log stream": a page with a chart bound to `/sales` and a `log-stream` on `build`, nothing pushed, `logsLoaded` false, `unfed` given; then the page of site-renderer-077 with `logsLoaded` and `filesLoaded` false | The skeleton (`aria-busy="true"`), not the `unfed` node; then the `unfed` node |
| site-renderer-080 | live-unfed-slot | `live.test.tsx` > "counts only what the page reads as pushed: its keys and its log streams, never a file (site-renderer-083)": the page of site-renderer-079, `unfed` given, with `data` `{ other: 1 }`, a line on `main` and one file | The `unfed` node draws |
| site-renderer-081 | live-unfed-slot | `renderer.test.tsx` > "reads data when an element drawn from root binds a prop or is a log stream": `siteReadsData` over three documents | False for a `heading` with literal text; true for a `log-stream`; true for a `section` whose child `markdown` binds `content` |
| site-renderer-082 | data-reads, live-unfed-slot | `renderer.test.tsx` > "reads only what a push can feed: a named key, and a log stream by its name or the default": `siteReadsData` and `siteDataReads` | False for a `markdown` bound to `""` and to `//x`; `{ keys: [], streams: ["main"] }` for a `log-stream` with no `stream`; false for a `log-stream` whose `stream` is `""`; `{ keys: ["sales", "a/b"], streams: ["build"] }` for a chart bound to `/sales/labels` and `/sales/series`, a markdown bound to `/a~1b` and two log streams on `build` |
| site-renderer-083 | live-unfed-slot | `live.test.tsx` > "counts only what the page reads as pushed: its keys and its log streams, never a file (site-renderer-083)": the page of site-renderer-079, `unfed` given, a line on `build`; then `data` `{ sales: null }` | The `unfed` node does not draw, both times |
| site-renderer-084 | skeleton-entry, live-skeleton | `package.json` exports `./skeleton`; source `live-skeleton.tsx` and `live-site.tsx` | `LiveSiteSkeleton` imports only `@adh-sdk/ui` and has no `'use client'`; LiveSite's loading state is that component (site-renderer-038 holds its shape) |
| site-renderer-085 | literal-fallback, keep-default-when-unresolved | `renderer.test.tsx` > "SiteRenderer — a binding keeps its literal (2.5)": "draws the literal of a description whose Data key has no data (2.5.2)", "draws the pushed value in place of the literal once it arrives (2.5.3)", "draws the newest pushed value when it is replaced (2.5.13)", "draws nothing for a binding with no literal and no data, as before (2.5.4)" | The literal draws with no data; the pushed value replaces it, and a newer push replaces that; with no literal and no data the element is an empty part with its pointer |
| site-renderer-086 | literal-fallback | `renderer.test.tsx` > "falls back to the literal when the Data key was pushed null or an empty string (2.5.11)" | The literal draws for data `null` and for `""` |
| site-renderer-087 | no-file-chosen, empty-part-for-missing-required | `renderer.test.tsx` > "SiteRenderer — an image or file link with no file chosen (2.2)": "draws nothing for a visitor, who has no renderEmptyPart (2.2.13)", "hands the host an empty part marked noFile, which a manager shows as No file chosen (2.2.12)", "does not mark a bound file prop that has no data as noFile: it waits for its data" | Nothing draws for a visitor; the host gets parts with `noFile: true` for an `image` with no `src` and a `file-link` with no `file`; a bound `file` with no data has no `noFile` |
| site-renderer-088 | starter-values | `features/adh-sites/src/__tests__/site-element-starters.test.ts` > "every kind in the catalog snapshot, freshly added": "saves a page holding one %s with no edits (2.2.1)", "saves a page holding one element of every kind at once (2.2.2)", "gives every required prop of %s a starter (2.2.6, 2.2.15)" | Each kind's starter element, and one of every kind together, pass the catalog's `documentSchema` and container rules; every required prop with no default has a starter |
| site-renderer-089 | live-document-draft | `live.test.tsx` > "3.3(d) draws a given document instead of the stored one, with the feed's data": a ready feed with `headline` and `other` data, a draft binding both, then the draft rerendered with a shorter `root` | both live values draw from the draft; after the rerender only the remaining element's value draws |
| site-renderer-090 | catalog-snapshot-shape | `catalog.test.ts` > "4.2.16 the adhsdk catalog snapshot knows file-list, with files (required) and title, neither bindable" | `file-list` is in the snapshot right after `link-list`, `files` required, neither prop bindable; `catalog.test.ts` > "8.1 the synced snapshot puts no cap on how many files a file list holds": `files` has no `maxItems` and no "up to" in its description |
| site-renderer-091 | file-list-adapter | `elements.test.tsx` > "file-list (adh-sites-ux-fixes 4.2)": "4.2.4 draws a file list holding one of the site's files", "4.2.5 draws a file list holding several of the site's files, in order", "4.2.6 shows the title of a file list that has one", "4.2.7 draws a file list without a title, with no title above it", "4.2.8 draws each file as a link showing its name", "4.2.9 shows each file's size", "8.1 draws a file list of 150 of the site's files, every one of them, in order" | one link per file in order, every one of 150 drawn, named by the file's name, its size under it; the title above only when given |
| site-renderer-092 | file-list-adapter, file-name-whole | `elements.test.tsx` > "4.2.10 each link downloads its file: the content address, saved under its name", "4.2.10 each link hands its file to the host when the host opens files itself" | with a `fileBase`, each row is an anchor to `<fileBase>/files/<id>/content` with `download=<name>`; with `onFileOpen` and no base, no anchor, and a click calls `onFileOpen(<id>)` |
| site-renderer-093 | file-list-adapter | `elements.test.tsx` > "4.2.21 leaves out a path the site holds no file for, never drawing it as a broken link", "4.2.21 draws nothing when none of its paths is a file the site holds" | `/files/gone.pdf` is not drawn and nothing links to it; a list of only unknown files draws nothing |
| site-renderer-094 | file-name-whole | `elements.test.tsx` > "file names shown whole and downloaded under (adh-sites-ux-fixes 4.1.10, 4.1.12, 4.2.22)": "4.2.22 a file list shows %s whole, and its link downloads under that name", "4.1.10 a file link shows %s whole, and 4.1.12 its Download saves under that name", "cuts only an https URL at its query and fragment", "4.1.14 a file link and an image referencing a name from before the change still resolve" | names with spaces, `?#%&`, accents, emoji and a leading dot show whole and download under themselves; an `https:` URL loses its query and fragment; older names still resolve |
| site-renderer-095 | live-render-ready, file-list-adapter, file-name-whole | `live.test.tsx` > "4.2.9 a file list shows each file's size from the feed", "4.1.12 a file list on a site whose bytes need the bearer saves the download under the original name" | LiveSite hands each file's `sizeBytes` to the renderer; a fetched file is saved under its whole name |
| site-renderer-096 | no-files-listed | `renderer.test.tsx` > "SiteRenderer — a file list (adh-sites-ux-fixes 4.2)": "4.2.11 draws nothing for a visitor when the list holds no files", "4.2.12 hands the manager's renderEmptyPart a part marked noFiles when the list holds no files", "4.2.17 draws a file-list through its adapter, never as Unknown element" | a visitor sees nothing; the host gets `{ id, type: "file-list", name: "File list", missing: ["files"], pointers: [], noFiles: true }`; a list with a file draws through its adapter |
| site-renderer-097 | starter-values | `features/adh-sites/src/__tests__/site-element-starters.test.ts` (site-renderer-088's cases, now over thirty-one kinds); `features/adh-sites/src/__tests__/SiteArranger.test.tsx` > "adds a file-list element with no files when File list is chosen (4.2.2)" | a fresh `file-list` is `{ files: [] }` and validates; it is an empty part until a file is added |
| site-renderer-098 | live-unfed-slot, data-reads | `live.test.tsx` > "draws a literal-carrying binding without data instead of the unfed slot (literal bindings are not waited on)": LiveSite, feed ready with a page holding a `heading` whose `text` is `{ $data: '/k', $literal: 'Hi' }`, `data` `{}`, `unfed={<p>Nothing yet</p>}` | `Hi` shows and `Nothing yet` does not |
| site-renderer-099 | live-unfed-slot, data-reads | `live.test.tsx` > "counts a push to a key bound only beside a $literal as pushed, while another part still waits (site-renderer-099)": LiveSite, a page holding a `heading` whose `text` is `{ $data: '/title', $literal: 'Hi' }` and a `stat-tile` whose `value` is `{ $data: '/sales' }`, `unfed` given; `data` `{}`, then `{ title: 'Pushed title' }` | `Nothing yet` with no data; with `title` pushed the page draws `Pushed title` and not `Nothing yet` |
| site-renderer-100 | data-reads | `renderer.test.tsx` > "awaits a key also bound without a $literal, and never a literal-only key in a container child (site-renderer-100)": `siteAwaitedReads` over a page binding `/title` from a `heading` with `$literal` `Hi` and from a `markdown` without one; then over a `section` whose child `heading` binds `/note` only beside the `$literal` `Typed` | `{ keys: ['title'], streams: [] }`; then `{ keys: [], streams: [] }`, while `siteDataReads` of the second page is `{ keys: ['note'], streams: [] }` |
| site-renderer-101 | resolve-file-refs, safety-verbatim-copy | `catalog.test.ts` > "the synced site file path rule (adh-sites-ux-fixes 4.1)": "refuses a name holding %s (site-renderer-101)" over `/files/a\u0085b.txt` (C1), `/files/invoice\u202efdp.exe` (bidirectional override), and the marks U+061C, U+200E and U+200F inside a name; "counts a name in characters (code points): 256 😀 are accepted, 257 refused (site-renderer-101)" | `isSiteFilePath` and `isSafeFileRef` false for each refused name; a name of 256 `😀` (512 UTF-16 code units) accepted, of 257 refused |
## Edge Cases

- **Null and empty input, document**: A `root` that is not an array, or an `elements` that is not an object, MUST draw an empty page. An `elements` entry that is an array or not an object MUST be treated as missing and draw the `Element "<id>"` placeholder. See **tolerate-malformed-document** and **placeholder-for-missing-id**.
- **Null and empty input, props**: `props` that is absent or not a plain object MUST fall back to the defaults (**ignore-non-object-props**). A non-string element `type` is converted with `String(type)` and draws the unknown-type placeholder.
- **Null and empty input, data**: Omitted `data`, `logs` and `files` MUST be empty objects. A `log-stream` naming a stream absent from `logs` draws its empty label `No log lines yet.`
- **Empty children**: A container with no children MUST draw its own frame with no child wrapper; `children` that is not an array MUST count as empty.
- **Boundary values, depth**: Containers at depth zero through seven MUST draw; the container enclosed by `maxDepth` (eight) others MUST draw the too-deep placeholder. Non-container elements are never refused for depth.
- **Boundary values, pointers**: An array index equal to the array length MUST resolve to `undefined`; an index with a leading zero MUST resolve to `undefined`.
- **Boundary values, file paths**: A site file path is accepted only as 1 to 256 characters (Unicode code points) after `/files/`, holding any whitespace (the narrow no-break space of a macOS screenshot's name among it), `?`, `#`, `%`, `&`, accents, emoji and a leading dot, and no control character (C0, DEL, C1), no bidirectional control (U+061C, U+200E, U+200F, U+202A–U+202E, U+2066–U+2069), no backslash (`\`), no `%2f` or `%5c`, nor an empty, `.` or `..` segment (`%2e` read as `.`) (vector site-renderer-101); a name the earlier, narrower rule took still passes; the empty pointer (`''`) resolves to all of `data`.
- **Error states, bound data of the wrong type**: A bound value of the wrong shape MUST draw the shape-error placeholder with the adapter's reason and MUST NOT stop the rest of the page (**shape-error-reason**).
- **Error states, throws**: An adapter or component that throws MUST draw `could not be drawn`; the source records it with `console.error` and does not report it further.
- **Error states, id consumed by a failure**: The id is marked drawn before the adapter runs, so an element that fails still counts as drawn and a second placement draws `drawn twice`, not a second attempt.
- **Error states, order of checks**: The source checks, in this order, missing id, unknown type, drawn twice, too deep, the title and subtitle fallbacks, missing required prop (an empty part, drawn by the host or not at all), then a file list holding no files (an empty part marked `noFiles`), then the adapter; the first that applies decides what draws.
- **Title and subtitle text**: A `title` whose text is an empty string or only spaces draws the site's title, the same as one with no text; a site whose description is only spaces draws no subtitle. A bound `text` that resolves to a non-empty string draws that string.
- **A file list with no files, or none it can show**: An empty `files` is an empty part (**no-files-listed**); a list whose every entry is refused, unknown to the site or unreachable draws nothing, for a manager too, since its entries are not empty but gone.
- **Empty part in a container**: An empty part inside a container takes the part's own slot; with no `renderEmptyPart` the container draws its frame around the parts that remain, and a container whose children are all empty draws its frame alone.
- **renderEmptyPart throws**: The empty part MUST sit in the element's error boundary (**empty-part-for-missing-required**), so a throw from the host's node draws `<Name>: could not be drawn`, like any other component.
- **Error states, error boundary retry**: The boundary's reset key is `propsResetKey(props)`, a serialization of the resolved props, so a failed element is tried again only when its resolved props change, not on every render. Props holding a bigint or a repeated reference still serialize; props whose serialization throws get the fixed key `[unserializable]` and stay failed.
- **Repeated ids in an accordion**: A child id listed twice in an accordion gives two panels keyed `0:<id>` and `1:<id>`, each with its own open state; the second draws `drawn twice` inside its panel.
- **Hostile values**: A bound or literal link, file path or markdown with `javascript:`, `data:`, a protocol-relative `//` path, encoded `..` segments or raw HTML MUST be refused by the sinks (**apply-sinks-to-bound-values**).
- **Concurrent access**: Not applicable. SiteRenderer is a React function component; adapters have no hooks and the walk runs synchronously inside one render, which is what makes the first-placement-wins rule well defined. The document and props are never mutated.
- **Offline or disconnected state, renderer**: Not applicable. The root entry fetches nothing, so it has no network state; it draws what it is given.
- **Offline or disconnected state, LiveSite**: The data layer's feed owns connectivity. LiveSite shows the skeleton while loading and the error note when the feed reports `error`; it adds no retry of its own.
- **Unknown newer element**: A document written with an element type newer than this SDK MUST draw the unknown-type placeholder instead of failing (the `type` is typed as any string).
- **Sync tool, bad ref or checkout**: Covered by **sync-requires-checkout**, **sync-reads-at-ref** and **sync-error-exit**.
- **Sync tool, concurrent runs**: Not applicable. The tool is a one-shot command that writes in a private temporary directory and only then overwrites the two tracked files.

## Configuration

SiteRenderer props:

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `document` | `SiteDocument` | required | The site document as stored: `schemaVersion`, `root` (ids) and `elements` (by id). Never changed. |
| `data` | `Readonly<Record<string, unknown>>` | `{}` | Each data key's value, as `GET .../data` answers. Bindings resolve against it. |
| `logs` | `Readonly<Record<string, readonly LogTailLine[]>>` | `{}` | Each log stream's lines, by stream name. |
| `fileIds` | `Readonly<Record<string, string>>` | `{}` | Site file paths (`/files/<name>`) to their file ids. Named `files`, path to URL, before file bytes went through the hub; renamed so a host still passing URLs fails to compile. |
| `fileBase` | `string \| null` | `null` | Where the site's file content addresses start, through the host's API base: a file's URL is `<fileBase>/files/<id>/content`. Null: a file has a URL only when `fileUrls` holds one. |
| `fileUrls` | `Readonly<Record<string, string>>` | `{}` | Blob URLs by file id, for files whose bytes the host fetched itself. They win over `fileBase`. |
| `fileSizes` | `Readonly<Record<string, number>>` | `{}` | Each site file's size in bytes, by file id: what a file list shows under each name. A file with no size here is listed without one. LiveSite builds it from the feed's files. |
| `onFileOpen` | `(fileId: string) => void \| null` | `null` | Opens a site file by id when a file link is clicked, for a host that fetches the bytes itself. Not given, a file link and a file list's rows are plain links to the file's URL, downloading under the file's name. |
| `themeKey` | `string \| null` | undefined | A key of `themes` from `@adh-sdk/themes`. Null, omitted or unknown: the host page's theme. |
| `colorMode` | `'system' \| 'light' \| 'dark' \| null` | `'system'` | Forces the theme's light or dark variant inside the page; `system` follows the host. |
| `site` | `{ title: string; slug?: string; description?: string \| null }` | undefined | The site's own text: a `title` element with no text draws `title`, or `slug` when the title is blank, a `subtitle` with no text draws `description` (nothing when there is none). |
| `renderEmptyPart` | `(part: SiteEmptyPart) => ReactNode` | undefined | Drawn in place of an element whose required props have no value yet. `SiteEmptyPart` is `{ id, type, name, missing, pointers }`. Not given, an empty part draws nothing. |
| `className` | `string` | undefined | Appended to the scope container's classes. |

LiveSite props:

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `target` | `AdhSiteTarget \| null` | required | The site to show, passed to `useSiteFeed`. Null shows the skeleton until the caller knows which site it is. |
| `className` | `string` | undefined | Applied to the skeleton container, each note and the SiteRenderer scope container. |
| `renderEmptyPart` | `(part: SiteEmptyPart) => ReactNode` | undefined | Passed to SiteRenderer as it is. |
| `unfed` | `ReactNode` | undefined | Drawn in place of the page when the page waits on data (a key bound without a `$literal`, or a log stream it shows) and nothing has been pushed to what it reads (none of the data keys it binds, a literal beside it or not, no line on a log stream it shows; a file never counts), once the feed's logs have loaded for a page that shows a log stream; the skeleton draws until they have. Not given, or on a page with no part that reads data, the page draws. |
| `noPage` | `ReactNode` | undefined | Drawn as it is instead of the default `This site has no page yet.` note when the site has nothing to draw: its document is not a page, or its `root` names no element. Not given, the default note draws. |
| `gone` | `ReactNode` | undefined | Drawn as it is instead of the default `This site is not available.` note when the feed is gone (a site the reader may not see, or one that does not exist). Not given, the default note draws. |
| `document` | `SiteDocument \| null` | null | A page to draw instead of the site's stored one, with the site's live data, logs and files: a layout being edited and not yet saved. Absent or null, the stored page draws. |

Package facts: entries `.` (`./src/index.ts` in the `development` condition, `./dist/index.js` otherwise) `./live` (`./src/live-site.tsx`, `./dist/live-site.js`) and `./skeleton` (`./src/live-skeleton.tsx`, `./dist/live-skeleton.js`). React 19 and the `@adh-sdk/data`, `markdown`, `themes` and `ui` packages are peer dependencies; `lucide-react` is the one dependency.

Adapter contract (`ElementAdapter`): a plain function `(props, ctx)` returning a node, no hooks. `props` are already resolved. `ctx` holds `fileIds`, `fileBase`, `fileUrls`, `fileSizes`, `onFileOpen`, `logs`, `children` (this element's ids), `renderChildren(ids, options)`, `childProps(id)` and `panel`. An adapter checks the shape of each value it reads and throws `ElementShapeError` with a short reason.

Sync tool: `python3 tools/sync_site_catalog.py <adhbackend checkout> [--ref <git ref>] [--check]`. The ref defaults to `origin/main`. Exit codes: 0 up to date or written, 1 drift found with `--check`, 2 failure.

## Deep Linking

Not applicable: the renderer and LiveSite define no routes or URL patterns. The host decides where a site is shown and gives LiveSite its `target`.

## Localization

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

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the renderer adds no animation of its own. Motion in the shared components it wraps (accordion, progress) is theirs. |
| Increase Contrast | Deferred to the theme and the `apt-*` tokens; the renderer sets no color values. See the open question on `token-contrast`. |
| Differentiate Without Color | Checklist rows use a glyph and a screen-reader-only status word beside the color; the alert has an icon and a title. The placeholder is text in a dashed box. Other tone-colored elements (badge, status pill) rely on their shared components' own treatment. |

## Feature Flags

Not applicable: the package reads no flag. Which elements exist is set by the catalog snapshot, not by configuration.

## Analytics

Not applicable: the renderer and LiveSite emit no events. The host and the data layer own any tracking.

## Privacy

- **Data collected**: None. The renderer collects no telemetry; it draws the data it is given.
- **Storage**: Not applicable. Nothing is stored; data lives in the host's props or the feed's state.
- **Transmission**: The root entry transmits nothing. A file or image the page shows is loaded by the browser from the URL in `files` or an `https:` URL the document names, and a link the user follows leaves the page. LiveSite's feed is the data layer's own request.
- **Retention**: Not applicable. The package keeps nothing between renders.
- **Note**: The sinks limit what a document or pushed data can make the page do: links to `https:`, `http:`, `mailto:`, a `/path`, `#fragment` or `?query`; files to `https:` or `/files/<name>`; markdown with no raw HTML and safe link destinations.

## Logging

Subsystem: `@adh-sdk/site-renderer` | Category: console

| Event | Level | Message |
|-------|-------|---------|
| Adapter throws a non-shape error | error | `site element "<name>" could not be drawn` with the error |
| Component throws while rendering | error | `site element "<name>" could not be drawn` with the error and component stack |

The renderer writes to `console.error` only; it uses no logging library. The sync tool prints `wrote:`, `would change:`, `up to date` and its errors to the standard streams.

## Platform Notes

- **SwiftUI**: Model the document as `Codable` types (an element `type` as a plain `String` so a newer one decodes), walk `root` in a View with a `drawn` set owned by one pass, and build one adapter per type as a function from resolved props and a context to a View. Draw the placeholder as a `Text` with a dashed `RoundedRectangle` overlay (`StrokeStyle(dash:)`) and `.accessibilityAddTraits(.isStaticText)`, since SwiftUI has no `note` role. Use `ErrorBoundary`-style containment by decoding and shape-checking props before building the View, because SwiftUI has no render-time catch. Open links with `Link` or `openURL` only after the same allowlist check. Scope a theme with an environment value on the page's root View rather than a CSS scope.
- **Compose**: Model the document with `kotlinx.serialization` (`type` as `String`), walk `root` inside one `@Composable` with a `mutableSetOf` of drawn ids created in `remember` per composition pass, and register adapters in a `Map<String, @Composable (Props, Ctx) -> Unit>`. Check shapes before calling the Composable, since a Composable that throws crashes the composition; there is no error-boundary equivalent. Draw the placeholder with `Modifier.border` and a dashed `Stroke(pathEffect = PathEffect.dashPathEffect(...))`, and `semantics { }` for the note. Scope a theme with a nested `MaterialTheme`. Open links with `LocalUriHandler.current.openUri` after the allowlist check.
- **React/Web**: Source is React 19 TypeScript at `packages/web/packages/site-renderer/src/` (`renderer.tsx`, `live-site.tsx`, `live-skeleton.tsx`, `elements/`, `placeholder.tsx`, `sinks.ts`, `site-document.ts`, `tones.ts`, `catalog/`), built with `tsup` as three ESM entries and typed by `tsc --emitDeclarationOnly`. Adapters are plain functions called inside the render (no hooks), which is what makes the draw-once order deterministic; the error boundary is a class component because only a class can catch render errors (the one documented exception to the repo's functional-components-only rule). `renderer.tsx` and `live-site.tsx` open with `'use client'` (`live-skeleton.tsx` does not), and `tsup` keeps the directive in `dist` through `esbuild-plugin-preserve-directives`. The theme scope is a CSS `@scope` rule generated by `ThemeStyle` from `@adh-sdk/themes`. `sync_site_catalog.py` is stdlib-only Python 3 (`argparse`, `subprocess`, `tempfile`, `pathlib`) that shells out to `git show` and the backend's `tsx`; it is tested with `python3 -m unittest tools/test_sync_site_catalog.py`, with `subprocess.run` faked. Tests are Vitest with Testing Library and jsdom, mocking `@adh-sdk/markdown`.
- **AppKit / UIKit**: On UIKit, build the page as a vertical `UIStackView` inside a `UIScrollView` and make one factory per element type returning a `UIView`. Shape-check before building the view, as there is no render-time catch. Show the placeholder as a `UILabel` in a view with a dashed `CAShapeLayer` border and `accessibilityTraits = .staticText`. On AppKit use `NSStackView`, `NSTextField` (non-editable) and the same layer-backed dashed border. Open a link with `UIApplication.open` or `NSWorkspace.open` only after the allowlist check; resolve a `/files/<name>` path through the files map before loading an image.
- **WinUI 3**: Build the page as a `StackPanel` (vertical, `Spacing="16"`) inside a `ScrollViewer`, one `UserControl` or a `DataTemplateSelector` entry per element type chosen by the element's `type` string; unknown types select a placeholder template. Draw the placeholder as a `Border` with `BorderBrush` from `ControlStrokeColorDefaultBrush`, `CornerRadius="8"` and a dashed edge by a `Rectangle` with `StrokeDashArray`, holding a `TextBlock` in `TextFillColorSecondaryBrush`; set `AutomationProperties.LandmarkType` or a `TextBlock` with `AutomationProperties.AccessibilityView="Content"` for the note. XAML has no error boundary, so shape-check props and wrap each element's build in `try`/`catch` in code-behind, falling back to the placeholder. Map containers to `StackPanel`, `Grid` (columns) and `Expander` (accordion, one open at a time through a shared group), and a table to `ListView` with a `Grid` header since there is no `DataGrid` in WinUI 3. Open links with `Launcher.LaunchUriAsync` after the same allowlist check (`https`, `http`, `mailto`, relative path, fragment, query). Scope the theme by setting `RequestedTheme` and a `ResourceDictionary` on the page's root element. A host fetching live data replaces LiveSite with its own `INotifyPropertyChanged` feed view model and a `ProgressRing` while loading. `python` tooling for the sync tool is unchanged on Windows: run it with `py -3 tools\sync_site_catalog.py <checkout>`; the checkout's `node_modules\.bin\tsx` is `tsx.cmd`, so the path check in the tool must be adapted.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/site-renderer/src/` | confirmed (1.9.2) |
| python | `packages/web/packages/site-renderer/tools/` | confirmed (1.9.0) |

## Design Decisions

- **Decision**: The root entry does no fetching, and the one part that does (LiveSite) is a separate `./live` entry.
  **Rationale**: A host that already holds a site document (a preview, a template picker) uses SiteRenderer without pulling in the data layer and its auth. The split is stated in the source comments for `index.ts` and `live-site.tsx`.
  **Approved**: pending

- **Decision**: The sinks apply the backend's own `safety.ts` functions, copied verbatim, to every value an adapter draws, literal or bound.
  **Rationale**: The backend validates literals on save but never sees pushed data, so the renderer repeats the rule where the value reaches the page. One copy of the rule means a literal and a pushed value meet the same check.
  **Approved**: pending

- **Decision**: The catalog and `safety.ts` are generated by `sync_site_catalog.py` from the backend at a git ref, and the tool reads files with `git show` and never switches the checkout.
  **Rationale**: The catalog is defined once, in the backend. Reading at a ref keeps the snapshot reproducible and leaves the developer's backend checkout where it is. The header in `safety.ts` records the ref and the last commit at that ref that changed `safety.ts`, so a reader can tell what it was synced from and `--check` reports drift only when the file itself changed, not whenever the backend's main advances.
  **Approved**: pending

- **Decision**: An element that cannot be drawn becomes a named placeholder, not an error or a blank, and the rest of the page draws.
  **Rationale**: A site author sees what to fix (`Chart: drawn twice`, `Chart: could not be drawn`) and a visitor still gets the rest of the page. A throw never leaves the page blank. Missing data is not such a fault and has its own decision below.
  **Approved**: pending

- **Decision**: Adapters are plain functions with no hooks, called while the renderer renders, so the walk is synchronous and in document order.
  **Rationale**: That makes "drawn twice" well defined: the first placement of an id in document order draws it, and a later placement draws the placeholder. The cost is that adapters cannot hold state; the stateful parts (accordion open state) live in the shared UI components.
  **Approved**: pending

- **Decision**: The error boundary resets on `propsResetKey(props)`, a JSON serialization of the resolved props, not on the props object.
  **Rationale**: `resolveProps` builds a new object on every render, so keying on the object reset the boundary on every feed tick and re-drew and re-logged an element that kept throwing. Props are JSON from the document and the feed, so a serialization changes exactly when their values do: an element that failed because of data that has since changed is retried, and one whose props are unchanged stays a placeholder. A value that cannot be serialized gets one fixed key, so its boundary stays failed until the element is drawn afresh.
  **Approved**: pending

- **Decision**: A list of ids is keyed `${n}:${id}` (and accordion panels `${i}:${id}`), the count or position first.
  **Rationale**: The count holds no colon, so a key reads back to exactly one (count, id) pair, and no id can take another placement's key. A suffix such as `id~1` could collide with a document id `id~1`: the catalog's id pattern forbids `~`, but the renderer also draws documents that break it.
  **Approved**: pending

- **Decision**: `SiteElementBoundary` is a class component, a deliberate exception to the repo's functional-components-only rule.
  **Rationale**: React offers error boundaries only as classes (`getDerivedStateFromError` and `componentDidCatch` have no hook form). The adh settings overlay's boundary is the same exception.
  **Approved**: pending

- **Decision**: An id is marked drawn before the adapter runs, so a failing element still consumes its id.
  **Rationale**: Document order stays the single rule for which placement wins, whether or not the first one succeeded.
  **Approved**: pending

- **Decision**: A binding that resolves to `undefined` leaves the default in place, while one that resolves to `null` sets the prop to `null`.
  **Rationale**: "Nothing there yet" keeps the catalog's default for a site whose data has not arrived, while an explicit `null` in the data is the site's own value. Only `undefined` counts as missing; the adapter's shape check then reports a `null` it cannot use.
  **Approved**: pending

- **Decision**: A required prop is judged missing only when it is `undefined` after defaults and bindings, and the catalog's depth rule is applied at draw time.
  **Rationale**: A bound prop with no data yet is an empty part, a state the site passes through, not a defect. Depth is enforced here because a document that predates a lower limit, or arrived without validation, must still not nest without bound.
  **Approved**: pending

- **Decision**: The element adapters are enumerated in one frozen map and a test holds it to the catalog snapshot.
  **Rationale**: A catalog sync that adds a type fails the test until an adapter exists, rather than drawing an unknown-type placeholder in production.
  **Approved**: pending

- **Decision**: All visible strings are English literals in the source, with no `labels` prop.
  **Rationale**: Site text comes from the document. The package's own notes and placeholder reasons are short and developer-facing. A host needing another language must wrap or fork; this is recorded as a failed compliance check, not hidden.
  **Approved**: pending

- **Decision**: LiveSite's gone state takes a host's node (`gone`) rather than a replacement string.
  **Rationale**: "Not available" is where a host has the most to say: the Sites visitor view draws an empty state with an icon, an explanation and a Sign in link for a signed-out reader. A node lets it do that without LiveSite learning about sign-in, and leaving the prop out keeps the plain note for every other host.
  **Approved**: pending

- **Decision**: An empty part draws what the host passes in `renderEmptyPart`, and nothing without it; the package has no words of its own for missing data.
  **Rationale**: The former placeholder, "<Element type>: waiting for data", named an internal type, told a manager nothing about how to fix it and showed visitors a hole (adh-sites-ui redesign, 2026-12-03). Only the host knows who is reading and how this site is fed: the Sites manager view draws the part's name in a visitor's words and its push commands, and a visitor's page passes nothing, so the part is left out.
  **Approved**: yes

- **Decision**: A `title` or `subtitle` with no text draws the site's own title or description.
  **Rationale**: Every template carried demo text in these elements and a new site kept it, so a site named "testing 123" opened under "Narratives run notes". Drawing the site's own text makes a rename in Settings rename the page heading, with nothing to keep in step.
  **Approved**: yes

- **Decision**: LiveSite decides a page is unfed from what the page reads (its data keys and log streams, never a file), only once the feed's logs have loaded for a page that shows a log stream, drawing the skeleton until then, and only when the host passes `unfed`.
  **Rationale**: The feed paints as soon as the site and its data are in (adh-sites-ui phase 6), so the logs can still be on their way; deciding earlier would flash the unfed state, or the page's empty parts, on a page fed only by its logs. A file feeds no part, so a page is not fed by one and does not wait for the files. A host that passes no `unfed` has nothing to flash, so its page draws at once.
  **Approved**: pending

- **Decision**: A site with nothing to draw takes the host's `noPage` node, the same way `gone` does, and a `root` that names no element counts as nothing to draw.
  **Rationale**: Only the host knows who is reading: a manager is told where to add a layout, a visitor is told the page fills in by itself. An empty `root` drew a blank page with the default note nowhere.
  **Approved**: pending

- **Decision**: A file list with no files is an empty part marked `noFiles`, and one whose entries are all gone or refused draws nothing; each row downloads under the file's own name, whole.
  **Rationale**: A fresh file list starts empty, and a manager needs to see where it sits on the page while a visitor must never see a hole; an entry the site no longer holds is not drawn as a broken link. A site file's name is stored as uploaded and files are served by id, so a `?` or `#` in the name is part of the name, never a query or fragment to cut.
  **Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | security |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | platform-compliance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The renderer separates concerns cleanly: the catalog, the sinks, the walk, the adapters, the placeholder and LiveSite are separate modules, and the fetching part is a separate entry. It is covered by Vitest suites for the catalog, elements, renderer, sinks and LiveSite and a Python suite for the sync tool, which together hold each requirement above a vector. Sanitization passes because every link, file and markdown value goes through the synced rules. Error handling and degradation pass because every failure draws a named placeholder or note and the rest of the page draws. The one failed check is must-make-user-facing-strings-localizable: the package's notes, placeholder reasons and empty labels are English literals with no externalization. The open question on `token-contrast` is the one point the source cannot settle.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.9.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.9.2 | 2026-12-15 | Mike Fullerton | literal-fallback: the unfed rule is exported as isUnfed, so the Sites Data editor starts from the value the page draws; no behaviour changed (adh-sites-ux-fixes phase 6 review) |
| 1.9.1 | 2026-12-14 | Mike Fullerton | safety.ts's synced header names origin/main, not the deleted phase 8 branch; no requirement changed (adh-sites-ux-fixes phase 9 review) |
| 1.9.0 | 2026-12-14 | Mike Fullerton | A file list holds any number of the site's files: the snapshot's file-list files carries no maxItems (adh-sites-ux-fixes phase 8) |
| 1.8.0 | 2026-12-14 | Mike Fullerton | LiveSite's unfed gate skips bindings that carry a $literal (siteAwaitedReads), so typed text draws before the first push (adh-sites-ux-fixes phase 6 review) |
| 1.7.0 | 2026-12-14 | Mike Fullerton | The file-list kind (31 catalog kinds): its adapter, fileSizes, the noFiles empty part and the { files: [] } starter; site file names shown and downloaded whole under the wider file name rule (adh-sites-ux-fixes phase 4) |
| 1.6.0 | 2026-12-14 | Mike Fullerton | LiveSite takes an optional document prop: draws a given page instead of the stored one, with the feed's live data |
| 1.5.0 | 2026-12-14 | Mike Fullerton | A binding may carry $literal, drawn when its data is undefined, null or empty; an image or file link with no file is an empty part marked noFile; starter values for every kind (adh-sites-ux-fixes phase 2) |
| 1.4.1 | 2026-12-07 | Mike Fullerton | SiteRenderer takes file ids as fileIds (renamed from files) |
| 1.4.0 | 2026-12-03 | Mike Fullerton | LiveSite noPage slot (also for a root naming no element); the unfed slot waits for logs and files; siteDocumentOf and siteReadsData exported; the planned empty-part vectors built |
| 1.3.2 | 2026-12-03 | Mike Fullerton | No requirement changed: safety.ts's header comment now names origin/main as the adhbackend ref the link and markdown rules were synced from. Recorded and re-confirmed. |
| 1.3.1 | 2026-12-03 | Mike Fullerton | Phase 3: vectors 074-076 and 078's site half point at their tests |
| 1.3.0 | 2026-12-03 | Mike Fullerton | adh-sites-ui redesign: an empty part draws the host's renderEmptyPart or nothing, never 'waiting for data'; title and subtitle with no text draw the site's title and description; LiveSite unfed slot |
| 1.2.0 | 2026-12-01 | Mike Fullerton | Phase 10: LiveSite's gone slot, a host's node drawn in place of the default not-available note (live-gone-slot, vector 072) |
| 1.1.0 | 2026-12-01 | Mike Fullerton | Follows the review fixes: 'use client' kept in dist, error boundary resets on propsResetKey, count-led keys for ids and accordion panels, SiteElementBoundary as the class exception, safety.ts stamped with its last-changing commit. |
