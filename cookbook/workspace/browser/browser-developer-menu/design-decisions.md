
**Decision**: Safari's whole Develop menu is shown, with the items the toolkit cannot honour disabled rather than left out.
**Rationale**: The menu reads as Safari's to anyone who knows it, while promising nothing it cannot deliver, as the Developer settings panel shows its deferred items (`principle-of-least-astonishment`).
**Approved**: pending

**Decision**: The menu is installed by the browser app over its own menu bar, never by the browser windows feature.
**Rationale**: An app whose browser windows are one feature among others gets no Developer menu (`separation-of-concerns`).
**Approved**: pending

**Decision**: Connect Web Inspector and Show JavaScript Console use WebKit's private inspector object, every selector checked at run time.
**Rationale**: No public API opens the inspector from a menu item; `isInspectable` only enables Inspect Element and Safari's own Develop menu. Checking with `responds(to:)` disables the items instead of crashing when WebKit drops a selector (`fail-fast`).
**Approved**: pending

**Decision**: Show Page Source shows the document as served, from the web archive, as a `.txt` file in a new tab.
**Rationale**: The archive's main resource is the bytes that arrived, not the DOM scripts changed; a `.txt` file is shown as text rather than rendered, and the UTF-8 byte order mark tells WebKit the encoding a file URL cannot carry.
**Approved**: pending

**Decision**: The menu does not auto-enable; every item's state is set before it opens and after each event.
**Rationale**: The enabled state accessibility reads stays current even for a menu nobody has opened, so automation and checks see the truth.
**Approved**: pending

**Decision**: Get Safari Technology Preview is left out.
**Rationale**: It downloads Apple's preview Safari, which has no meaning in another browser.
**Approved**: pending

