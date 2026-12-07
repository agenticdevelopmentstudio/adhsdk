
- **A stream list that is empty**: the feed MUST be `ready` with `logs` `{}` and `logsLoaded` true; an `empty` stream the stream's `ready` lists with `lastSeq` 0 is not read (feed-030).
- **A stream's first lines when the stream lists none yet**: a stream created after the first load listed them has no held lines, so a `ready` naming it with `lastSeq` above 0 MUST read its newest 500 lines (feed-030).
- **Log lines out of order, repeated, or past the cap**: lines MUST be merged in seq order, a repeated seq MUST be dropped and a stream over 1000 lines MUST keep the newest 1000 (feed-034, feed-035, feed-036).
- **A log event for a stream not yet held**: `mergeSiteLogLines` MUST add the stream with the event's lines; with no new lines it MUST add it empty (feed-036).
- **A `ready` that arrives before the first load finishes**: it MUST be kept and caught up to when the first load finishes (feed-029); a second `ready` before then replaces the first.
- **A stream event after the feed is gone**: it MUST be ignored (feed-042); the feed does not return to `ready`.
- **A late answer after the last subscriber left**: it MUST be dropped; no state changes and no timer starts (feed-045).
- **A site that vanishes between events**: the site's own 404 on a refetch MUST set `gone` (feed-024); a 404 from the data or stream list MUST only ask the site (feed-023).
- **A backend with no notification hub, no `EventSource`, or a stream that reaches CLOSED**: the transport drops to polling, and each poll MUST refetch the site and data and read tails after the last seq held, or the newest 500 for a stream with none held (feed-044); this is the one path `onPoll` serves.
- **A file list with no files**: the feed MUST NOT run the file refresh timer; the first non-empty list starts it (feed-045).
- **A file changed by someone else while no stream runs**: the list MUST be refetched every 10 minutes while files exist (feed-045).
- **Concurrent reads**: two data reads in flight can land in either order; only the one that began last is written, and an older one landing late is dropped (`data-read-ordering`, feed-050); the site read is protected by revision, and a stream `data` event beats a data read in flight (feed-038, feed-043).
- **Concurrent first loads**: a second first load MUST NOT start while one is in flight (feed-015).
- **A reconnect the browser makes on its own**: it brings a `ready`, and a `ready` MUST read the data and files again (feed-031); no poll runs.
- **An unreachable server on the first load**: the feed MUST be `error` with the failure's message, retried on the 2 s doubling schedule up to 60 s, and MUST recover without a reload when a read succeeds (feed-011, feed-012).
- **Malformed stream payloads**: an unparseable or mis-shaped payload MUST be ignored, never thrown (feed-046).
- **Cancellation**: the feed has no abort for a read in flight; closing the feed makes the answer land as a no-op (feed-045). A cached read joined by `cache.site.read` is the cache's to cancel.
- **A target with no token for a manager**: not applicable; `siteReadIsAuthed` is true for a manager, so its stream always carries the token (feed-028).

