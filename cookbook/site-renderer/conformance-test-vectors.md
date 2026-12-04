
Vectors name the Vitest test (`file` > test title) or the Python `unittest` method they derive from. A vector marked "source" derives from the named function, not a test.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| site-renderer-001 | resolve-top-level-bindings, resolve-json-pointer | `renderer.test.tsx` > "resolves a binding, unescaping ~1 in a key": heading text bound to `/run/a~1b`, data `{ run: { 'a/b': 'Bound heading' } }` | The text `Bound heading` is on the page |
| site-renderer-002 | keep-default-when-unresolved, apply-catalog-defaults | `renderer.test.tsx` > "leaves the default in place when a binding resolves to nothing": progress-bar `{ done: 3, total: 4 }`, `showPercent` bound to `/nowhere`, data `{}` | `75%` is shown (the catalog default `showPercent` true applies) |
| site-renderer-003 | placeholder-for-unknown-type, display-name | `renderer.test.tsx` > "names an unknown type and a missing required prop...": root `a` of type `gauge` | A placeholder whose text includes `Unknown element "gauge"` |
| site-renderer-004 | empty-part-for-missing-required, no-waiting-placeholder | Same test: a chart whose `labels` and `series` are bound to missing data, no `renderEmptyPart` | Nothing is drawn in the chart's place; no `data-site-placeholder` and no text `waiting for data` |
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
| site-renderer-019 | adapter-coverage | `elements.test.tsx` > "covers exactly the catalog types" | The sorted `ELEMENT_ADAPTERS` keys equal the sorted catalog types, thirty of them |
| site-renderer-020 | adapter-coverage | `elements.test.tsx` > "draws <type> from its sample props", once per catalog type | Each adapter returns output with a first child |
| site-renderer-021 | shape-error-reason | `elements.test.tsx` > "throws ElementShapeError for table rows given a string": rows `'not rows'` | The table adapter throws `ElementShapeError` |
| site-renderer-022 | placeholder-appearance | `elements.test.tsx` > "SiteElementPlaceholder names the element and the reason": name `Chart`, reason `drawn twice` | The text `Chart: drawn twice` and an element with `data-site-placeholder` |
| site-renderer-023 | refuse-unsafe-links | `sinks.test.ts` > "siteSafeHref refuses javascript: links": `javascript:alert(1)` and ` java\tscript:alert(1)` | Both return `undefined` |
| site-renderer-024 | refuse-unsafe-links | `sinks.test.ts` > "passes allowed links as written": `https://example.com/a`, `#top`, `42` | The first two return as written; `42` returns `undefined` |
| site-renderer-025 | resolve-file-refs | `sinks.test.ts` > "maps a /files/ path through files": `/files/a.png` with that key in `files` | `{ url: 'https://bucket.example/a.png?sig=1', refused: false, missing: false }` |
| site-renderer-026 | resolve-file-refs | `sinks.test.ts` > "maps a /files/ path by its name too": `files` keyed `a.png` | The `url` is that entry's URL |
| site-renderer-027 | report-missing-and-refused-files | `sinks.test.ts` > "refuses /files/../x" | `{ refused: true, missing: false }` |
| site-renderer-028 | report-missing-and-refused-files | `sinks.test.ts` > "reports a file the site does not hold as missing": `/files/b.png` | `{ refused: false, missing: true }` |
| site-renderer-029 | resolve-file-refs, report-missing-and-refused-files | `sinks.test.ts` > "passes an https URL as is, and refuses other schemes" | `https://cdn.example/x.png` returns as the `url`; `data:image/png;base64,AAAA` has `refused` true |
| site-renderer-030 | plain-text-unsafe-markdown | `sinks.test.ts` > "finds markdown holding <script> unsafe" and "finds plain markdown safe" | `markdownIsSafe` is false for `Hello <script>alert(1)</script>` and true for a heading, a safe link and an inline code span holding a tag |
| site-renderer-031 | binding-shape | `catalog.test.ts` > "is a binding only as an object whose only key is $data, holding a string" | `{ $data: '/a' }` true; `{ $data: 1 }`, `{ $data: '/a', extra: 1 }`, an array and `null` false |
| site-renderer-032 | resolve-json-pointer | `catalog.test.ts` > "resolves a pointer through objects and arrays, unescaping ~1 and ~0" | `/a~1b/c~0d/1` gives 20; `''` gives `data`; index 2, a missing key and `no-slash` give `undefined` |
| site-renderer-033 | catalog-snapshot-shape | `catalog.test.ts` > "holds 30 elements, 9 templates and schema version 1" | `schemaVersion` 1; thirty elements; nine templates |
| site-renderer-034 | skip-null-defaults, apply-catalog-defaults | `catalog.test.ts` > "gives each prop its default, skipping null defaults": `propDefaults('log-stream')`, `propDefaults('gauge')` | The first holds `stream: 'main'` and no `title`; the second is `{}` |
| site-renderer-035 | catalog-lookups | `catalog.test.ts` > "looks elements up by type" | `chart` has type `chart` and name `Chart`; `gauge` is `undefined` |
| site-renderer-036 | look-up-status-tone | `catalog.test.ts` > "maps failed to danger in the status-pill tones" | `siteStatusTone('FAILED')` is `danger`; `('Shipping', { shipping: 'info' })` is `info`; `'unheard-of'` is `neutral` |
| site-renderer-037 | map-site-tones | `catalog.test.ts` > "maps every site tone to a family tone" | The map equals the five pairs listed in the requirement |
| site-renderer-038 | live-skeleton, live-subscribe | `live.test.tsx` > "shows skeletons while loading": status `loading`, a visitor target | At least one skeleton element; `useSiteFeed` called with the target |
| site-renderer-039 | live-gone | `live.test.tsx` > "says the site is not available when gone" | `This site is not available.` |
| site-renderer-040 | live-error | `live.test.tsx` > "shows the error message on error": error `The hub could not be reached.` | The `alert` role element has that text |
| site-renderer-041 | live-render-ready, scope-container | `live.test.tsx` > "draws the site with the feed's data when ready": heading bound to `/headline`, data `{ headline: 'Live headline' }` | `Live headline` shows and a `data-site-scope` container exists |
| site-renderer-042 | live-no-page | Source (`siteDocumentOf`): feed status `ready`, site `document` is `null` or lacks an array `root` | The note `This site has no page yet.` |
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
| site-renderer-073 | empty-part-for-missing-required | A chart whose `labels` is bound to `/sales/labels` and `series` to `/sales/series`, data `{}`, `renderEmptyPart` returning `<p>{part.name} empty</p>` | `Chart empty` is drawn in the chart's place; the part passed has `type` `chart`, `missing` `['labels', 'series']`, `pointers` `['/sales/labels', '/sales/series']` |
| site-renderer-074 | title-falls-back-to-site-title, fallback-before-required-check | A `title` element with no `text`, `site` `{ title: 'Release board' }` | An `h1` reading `Release board`; no placeholder and no empty part |
| site-renderer-075 | title-falls-back-to-site-title | A `title` element with `text` `'  '`, no `site` | Nothing is drawn |
| site-renderer-076 | subtitle-falls-back-to-description | A `subtitle` element with no `text`, `site` `{ title: 'Release board', description: 'What ships this week' }`, then the same with `description` null | `What ships this week` as a muted paragraph; then nothing |
| site-renderer-077 | live-unfed-slot | LiveSite, feed ready with a page holding a chart bound to `/sales`, `data` `{}`, `logs` `{}`, `files` `{}`, `unfed={<p>Nothing yet</p>}` | `Nothing yet` shows and no SiteRenderer scope; with one data key the page draws instead; a page whose only element is a `heading` with literal text draws that heading, never `Nothing yet` |
| site-renderer-078 | live-render-ready | LiveSite, feed ready, site `{ title: 'Board', description: null }`, a `renderEmptyPart` | SiteRenderer receives `site` `{ title: 'Board', description: null }` and the same `renderEmptyPart` |
