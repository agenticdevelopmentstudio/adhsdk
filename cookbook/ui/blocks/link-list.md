---
id: 598bbb0d-199d-4d3f-936c-7cf3b9f15aa5
title: "LinkList"
type: recipe
version: 1.1.1
status: review
language: en
created: 2026-11-21
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A list of links: an icon by kind, the title as a new-tab link, a muted description, a bounded linked thumbnail for images, and a struck-through \"missing\" row for a target that is gone."
platforms:
  - typescript
  - web
tags:
  - block
  - links
  - list
  - ui
ingredients: []
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---
# LinkList
## Overview
`LinkList` in `@adh-sdk/ui` renders `links` (`LinkItem[]`) as a `<ul>`. Each row has a lucide icon (Image for an image, File for kind `file`, Globe otherwise), the title as an `ExternalLink` when `href` is set, the description muted under it, and for an `image` with an `href` a bounded thumbnail that links to the `href`. A `missing` row shows the struck-through dim title and a "missing" label, with no link and no thumbnail. A file row can name what it downloads as (`download`, the anchor's `download` attribute), or hand the click to its host (`onOpen`), whose title is then a button styled as a link: the Sites renderer's file list uses both, the first when the file's bytes are at a public address and the second when the host must fetch them with a bearer.
## Ingredients
None: the block composes `ExternalLink`, `EmptyState`, lucide icons and the shared `cn` helper directly.
## Integration Requirements
- **render-row-per-link**: The block MUST render a `<ul>` with one `<li>` per link, in the order given.
- **render-icon**: Each row MUST show a decorative icon: Image when `image`, else File when `kind` is `file`, else Globe.
- **link-title**: A title with an `href` MUST render as an `ExternalLink` (new tab, `noopener noreferrer`, no arrow glyph); without an `href` it is plain text.
- **download-name**: A link with `download` and an `href` MUST carry that name as the title anchor's `download` attribute, so the target is saved under it; without `download` the anchor has no `download` attribute.
- **open-by-host**: A link with `onOpen` that is not `missing` MUST render its title as a `<button type="button">` styled as a link (the blue link text, no border or background, a gold focus ring) that calls `onOpen` when clicked, and no title anchor, even when it has an `href`. A `missing` row ignores `onOpen`.
- **render-description**: A description MUST render muted under the title.
- **thumbnail-images**: A link with `image` and an `href` MUST show an `<img loading="lazy" alt="">` no taller than 12rem, rounded and bordered, wrapped in a link to the `href`. Other links show no thumbnail.
- **mark-missing**: A `missing` row MUST show the title struck through in the dim text token with a "missing" label, and MUST NOT render a link or a thumbnail.
- **show-empty**: An empty list MUST show `emptyLabel` (default "No links yet.") in the shared `EmptyState` and no `<ul>`.
- **forward-class**: The block MUST merge `className` into its root element.
## Layout
```
[globe] Title  (new-tab link)
        muted description
[file]  Report (new-tab link)
[image] Photo  (new-tab link)
        [ thumbnail, links to the image ]
[globe] Gone (struck, dim)  missing
```

- Icons (lucide): `Image`, `File`, `Globe`, all `size-4 shrink-0 text-apt-text-muted`, `aria-hidden`.
- Thumbnail: `max-h-48 rounded-md border border-apt-border`.
- Missing: title `line-through text-apt-text-dim`, label `text-xs text-apt-text-dim`.
## Shared State
The block holds no state; every prop flows down into a composed part.
## Integration Test Vectors
| ID | Requirements | Input | Expected |
|---|---|---|---|
| T1 | render-row-per-link | three links | a `<ul>` with three items in order |
| T2 | link-title | a link with and without `href` | an anchor with `target="_blank"` and `rel` containing `noopener`, else plain text |
| T3 | render-icon | an image, a file and a url link | three decorative icons, one per kind |
| T4 | render-description | a link with a description | the description is shown muted |
| T5 | thumbnail-images | an image with and without `href`, a non-image with `href` | one lazy `<img alt="">` inside a link to the `href`; no other thumbnails |
| T6 | mark-missing | a missing link with `href` and `image` | struck-through dim title, "missing" label, no anchor, no `<img>` |
| T7 | show-empty | `links={[]}`, with and without `emptyLabel` | the label shown, no list |
| T8 | forward-class | `className="mt-2"` | the root carries it |
| T9 | download-name | a file link with `href` and `download: "narratives-brief.pdf"`, drawn by the renderer's file list | the title anchor carries `download="narratives-brief.pdf"` (site-renderer elements.test.tsx "4.2.10 each link downloads its file: the content address, saved under its name") |
| T10 | open-by-host | a file link with `onOpen` and no `href`, drawn by the renderer's file list; click its title | a button named by the title and no anchor; `onOpen` called (site-renderer elements.test.tsx "4.2.10 each link hands its file to the host when the host opens files itself") |
## Edge Cases
- **No `href`** renders the title as text, and an image gets no thumbnail.
- **An `image` that is also `kind: "file"`** shows the Image icon.
- **A missing row ignores `href`, `download` and `onOpen`**: nothing links to or opens a target that is gone.
- **`onOpen` wins over `href`** for the title; an `image` row with both still shows its thumbnail, linked to the `href`.
- **Keys are indices**: the list is display-only and has no stable ids.
## Platform Notes
- **Swift / SwiftUI**: Not applicable until a SwiftUI port; translate LinkList as a `VStack` of rows.
- **Kotlin / Compose**: Not applicable until a Compose port; use `Column` with one row composable per item.
- **React / Web (TypeScript)**: Exported from `@adh-sdk/ui` (`@adh-sdk/ui/blocks/link-list`). `ExternalLink` and `EmptyState` come from `@adh-sdk/ui`; icons come from `lucide-react`.
- **AppKit / UIKit**: Not applicable until a native port; use `NSStackView`/`UIStackView`.
- **WinUI 3**: Not applicable until a WinUI port; use `StackPanel`.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/link-list.tsx` | confirmed (1.1.0) |

## Design Decisions

**Decision**: The thumbnail is decorative (`alt=""`) and the title carries the link name.
**Rationale**: A thumbnail beside a text link of the same target would otherwise be announced twice.
**Approved**: pending
## Compliance

| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Statuses rest on the block's source and its test file in `packages/web/packages/ui/src/__tests__/`, which asserts every requirement above.
## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.1.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.0 | 2026-12-14 | Mike Fullerton | LinkItem.download and LinkItem.onOpen: a row that downloads under a name, or hands its click to the host (adh-sites-ux-fixes phase 4) |
| 1.0.0 | 2026-11-21 | Mike Fullerton | Initial recipe. |
