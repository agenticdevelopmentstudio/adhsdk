
- **Data collected**: None of its own. It holds a site's record, data values, log lines and file records (each file's id, path, type and size, never its bytes) for the renderer.
- **Storage**: In memory only, in a module-scoped registry keyed by feed key; a manager's site and data are also held by the toolkit query cache through `SiteFeedCache`. Nothing is written to browser storage by this module.
- **Transmission**: A manager's and a signed-in visitor's reads and stream carry the credential; a signed-out visitor's reads and stream carry none (`anonymous` is set when `siteReadIsAuthed` is false). The transport sends the token for an authenticated stream in the stream URL's query string, because an event stream cannot set a header. A file's bytes are not read by the feed: the renderer reads them by `id` from the content route, with the reader's credential unless the site is public and active.
- **Retention**: Until the last subscriber leaves, when the feed's entry is deleted; the query cache's own retention governs a manager's cached site and data.

