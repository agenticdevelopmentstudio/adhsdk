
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

