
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

