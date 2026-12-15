
`@adh-sdk/site-renderer` draws an ADH Sites page. A site is a JSON document: a `root` list of element ids and an `elements` map from id to an element (`type`, `props`, and `children` ids on containers). The package turns that document, plus the data the site holds, its log streams and its uploaded files, into a React page. It has three parts.

- **The renderer** (`SiteRenderer`, the root entry): a pure draw. It fetches nothing and does no auth. It walks `root` in order, gives each element the catalog's default props, resolves bindings against the data, and hands the element to its adapter. An element it cannot draw becomes a named placeholder, so the rest of the page still draws.
- **LiveSite** (the `@adh-sdk/site-renderer/live` entry): the one part that fetches. It joins the data layer's `useSiteFeed` to `SiteRenderer` and adds the loading, gone, error and empty states.
- **The skeleton** (`LiveSiteSkeleton`, the `@adh-sdk/site-renderer/skeleton` entry): the rows LiveSite draws while it loads, on their own entry that imports only `@adh-sdk/ui`, so a host's loading fallback draws the same rows without pulling in the data layer.
- **The catalog snapshot**: a tracked copy of the backend's site catalog (thirty-one element types, nine templates, the document rules) and a verbatim copy of the backend's link and markdown safety rules, both written by a Python tool, `tools/sync_site_catalog.py`, and never edited by hand.

The backend validates a document's literals when the document is saved, but it never sees data pushed later. The renderer therefore applies the same link, file and markdown rules to every value it draws, literal or bound, using the backend's own functions from the synced copy.

The package also exports the helpers a host needs around the renderer: `isBinding`, `resolvePointer`, `siteDocumentOf` (a stored document read as a site document, or null), `siteReadsData` (whether a page reads data), `siteDataReads` (the data keys and log streams it reads), `siteDataKeyOf` and `siteLogStreamOf`, `bindingLiteral` and `siteBinding` (**binding-shape**), the starter helpers (**starter-values**), `SITE_FILE_PROPS`, `SITE_FILE_LIST_PROPS`, `siteFileName`, the catalog lookups, the safety functions, `SITE_TONE_TO_FAMILY`, `siteStatusTone`, `ELEMENT_ADAPTERS`, `ElementShapeError`, `SiteMarkdownText` and `SiteElementPlaceholder`.

