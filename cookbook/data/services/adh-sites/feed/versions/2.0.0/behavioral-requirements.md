
### Keys and sharing

- **feed-key-manager**: `siteFeedKey` MUST return `manager:<ecosystemId>/<slug>` for a manager target, whether or not a token is held.
- **feed-key-visitor**: `siteFeedKey` MUST return `visitor:<owner>/<slug>:in` for a visitor with a token and `visitor:<owner>/<slug>:anon` for one without, because the two read through different routes.
- **one-feed-per-key**: `subscribeToSiteFeed` MUST reuse the feed already registered under a key, so one key costs one first load and one stream however many listeners subscribe.
- **first-subscriber-owns-cache**: A feed MUST keep the cache and signed-in state it was created with; a later subscriber's `cache` argument MUST NOT replace them.
- **cache-for-manager-only**: A feed MUST use the `SiteFeedCache` only when the target is a manager; a visitor's feed MUST read the network even when a cache is passed.
- **last-unsubscribe-closes**: When the last listener leaves, the feed MUST close: it MUST close the stream handle, clear the coalescing timer, the file refresh timer and the retry timer, remove the entry from the registry, and drop every answer that lands afterwards.
- **default-snapshot**: `readSiteFeed(key)` MUST return the loading state (`status: 'loading'`, `site: null`, empty frozen `data`, `logs` and `files`, `error: null`, `logsLoaded: false`, `filesLoaded: false`) when no feed is registered under the key, and it MUST be the same state `useSiteFeed` returns on the server.

### The hook

- **hook-null-target**: `useSiteFeed(null)` MUST read nothing, open no subscription and return the loading state.
- **hook-key-names-feed**: `useSiteFeed` MUST keep one subscription when a caller passes a new target object each render with the same key; the key, not the object, names the feed.
- **hook-signed-in-in-key**: `useSiteFeed` MUST read whether a token is held on each render and use it in the key, so a token appearing or leaving moves the hook to the other visitor feed.
- **hook-manager-cache**: For a manager target, `useSiteFeed` MUST give the feed a cache built by `managedSiteFeedCache` from the toolkit query client and the tenant id, so it reads the same entries `useManagedSite` and the Data topic read.

### Publishing

- **coalesce-window**: A change MUST update the working state at once and publish it to the snapshot `readSiteFeed` returns after `SITE_FEED_COALESCE_MS` (150 ms); changes inside one window MUST publish once, and each listener MUST be called once per publish.
- **listeners-walked-from-copy**: Publishing MUST walk a copy of the listener set, so a listener that unsubscribes during the walk does not disturb it.
- **no-op-update-publishes-nothing**: A change that returns the state it was given MUST NOT schedule a publish.

### First load

- **first-load-paints-on-site-and-data**: The first load MUST read the site and the data together and move `status` from `loading` to `ready` once both are in, before the log tails and the file list are read.
- **tails-and-files-follow**: After the feed is `ready`, the first load MUST read the log tails (`fetchSiteLogStreams`, then each stream's newest `SITE_FEED_TAIL_LINES` lines, 500) and the file list, and MUST set `logsLoaded` and `filesLoaded` each when its read has finished or failed.
- **tails-and-files-failure-not-the-site's**: A failure of the stream list, a tail or the file list in the first load MUST NOT change `status`; the flag is set all the same and the stream's `ready`, a resync or a poll fills it in.
- **first-load-error-state**: A first load that fails, other than on the site's own 404, MUST set `status` to `error` and `error` to the failure's message, or to `The site could not be loaded.` when it has none, and MUST schedule a retry.
- **retry-backoff**: A failed first load MUST be retried after `SITE_FEED_RETRY_MS` (2 s), each further retry waiting twice as long (4 s, 8 s, 16 s, 32 s) and never longer than `SITE_FEED_RETRY_MAX_MS` (60 s); the count restarts when a first load succeeds.
- **first-load-success-clears-error**: The first load that succeeds MUST move `status` from `error` or `loading` to `ready` and clear `error`.
- **first-load-single-flight**: A retry, a poll or a stream `ready` MUST NOT start a first load while one is in flight, nor once the feed is closed or gone.
- **retry-now-on-connect-or-poll**: While `status` is `error`, a stream `ready` or a poll MUST run the first load at once, cancelling the pending backoff, and the poll MUST NOT run its usual reads in that case.
- **site-404-gone**: A 404 on the site's own read in the first load MUST set `status` to `gone`, MUST NOT schedule a retry, and MUST close the stream (or its poll fallback), since a gone feed reads nothing it brings. Every way the feed becomes gone closes it.
- **other-first-load-404-retries**: A 404 on the data read in the first load MUST be a failure (status `error`, retried), not a gone site.
- **stream-list-404-first-load**: A 404 on the stream list in the first load MUST leave the feed `ready` with `logsLoaded: true` and empty `logs`.
- **log-stream-404-dropped**: A 404 on one log stream's read MUST drop that stream from `logs` and leave the site and every other stream as they were, in the first load and in every later read.
- **files-404-empty**: A 404 on the file list MUST empty `files` and MUST NOT ask whether the site is gone.
- **other-404-asks-site**: A 404 on a later data read or stream-list read MUST trigger a fresh read of the site; the site's own 404 then sets `gone`, and a site that answers leaves the feed as it was.
- **later-failures-wait**: A later read that fails other than by 404 MUST leave the state unchanged and wait for the next event or poll; no retry is scheduled and `error` is not set.

### The cache

- **manager-first-paint-from-cache**: A manager's first load MUST read the site and the data through `cache.site.read` and `cache.data.read`, which answer from a fresh cached read, join one in flight or read and keep the answer, and MUST NOT read the network itself.
- **later-reads-fresh-and-written-back**: Every read a manager's feed makes after the first load MUST go through `cache.site.fetch` and `cache.data.fetch`, which always read anew and write the answer back to the cache.
- **data-changed-notified**: Each stream `data` event for a manager's feed MUST call `cache.dataChanged()` once, so a cached read of the data is no longer fresh.

### The stream

- **stream-connection**: The feed MUST open the stream at `siteBasePath(target, signedIn)` plus `/stream`, listening for every name in `ADH_SITE_STREAM_EVENTS` (`ready`, `data`, `log`, `file`, `site`, `resync`, `deleted`, `unavailable`), closing on `deleted` and `unavailable`, and open it with no token exactly when `siteReadIsAuthed(target, signedIn)` is false.
- **ready-before-load-is-kept**: A `ready` that arrives before the first load has finished its tails and files MUST be kept, and the feed MUST catch up to it when the first load finishes; a `ready` that arrives after MUST be caught up to at once.
- **ready-records-time**: Each `ready` MUST advance a count of the `ready`s that have arrived, and each data and file-list read MUST record that count when it begins, which the catch-up compares. A count, not a clock: a read and a `ready` in the same millisecond MUST still be ordered.
- **catch-up-site**: Catching up MUST refetch the site when none is held or when the `ready`'s `site.revision` differs from the held revision, and MUST NOT read it when they match.
- **catch-up-tails**: Catching up MUST read, for each stream in the `ready`, only what is missing: the lines after the last held seq when the `ready`'s `lastSeq` is greater, the newest 500 lines when no lines are held and `lastSeq` is above 0, and nothing when no lines are held and `lastSeq` is 0 or when the last held seq equals `lastSeq`.
- **catch-up-data-and-files**: Catching up MUST read the data and the file list again unless the read held began after the latest `ready` arrived (its recorded count equals the current count, which is above 0); a data read answered from a cached read (start unknown) MUST count as not held, so it is read again.
- **reconnect-reads-again**: A reconnect the browser makes on its own brings a new `ready`, and that `ready` MUST read the data and the file list again.
- **data-event-applies**: A `data` event MUST set the key's value, or delete the key when `deleted` is true; an event whose payload does not parse or has no string `key` MUST be ignored.
- **data-event-beats-read-in-flight**: A key the stream set or deleted while a data read was in flight MUST keep the stream's value or absence when the read lands; the record of touched keys MUST be cleared when no data read is in flight.
- **log-event-merges**: A `log` event MUST merge its lines into the named stream; an event whose payload does not parse, has no string `stream` or has no array `lines` MUST be ignored.
- **log-merge**: `mergeSiteLogLines` MUST drop any seq already held (and any repeated within the batch), return lines in seq order, keep only the newest `SITE_FEED_MAX_LINES` (1000), and return the `logs` object it was given when nothing is new and the stream is already held; when nothing is new and the stream is not held it MUST add the stream with an empty list.
- **file-event-refetches**: A `file` event MUST refetch the file list, because the event does not carry the file's record.
- **site-event**: A `site` event whose revision equals the held revision but whose `state` differs MUST update the held site's `state` in place; one whose revision differs, or that arrives while no site is held, MUST refetch the site; an event that does not parse MUST be ignored.
- **resync-reads**: A `resync` event MUST refetch the data and every log tail (the newest 500 lines of each listed stream), and the file list while no read of it has answered (the first load's failed).
- **gone-on-closing-event**: A `deleted` or `unavailable` event MUST set `status` to `gone`, stop the file refresh timer and cancel any pending retry; the feed MUST ignore every later stream event and read.
- **older-site-never-wins**: A site read whose revision is lower than the held site's MUST NOT replace it.
- **data-read-ordering**: Each data read MUST take a per-site sequence number when it begins, and its answer MUST be written (to `data`, and to when the data was last read) only when no newer data read has begun since. Once a newer read has begun, an older answer landing after it MUST be dropped, so an older answer never overwrites a newer one, in either landing order. A newer read that then fails MUST leave the held data, for the next poll, `ready` or resync to read again.

### Polling and file refresh

- **poll-reads**: With no live stream, each poll MUST refetch the site and the data, read each held stream after its last held seq (and a listed stream with no held lines from its newest 500), and MUST NOT read the file list (the file timer does) once a read of it has answered; while none has (the first load's failed), each poll MUST read it, since on a feed with no stream nothing else would.
- **file-refresh-interval**: While `files` is non-empty the feed MUST refetch the file list every `SITE_FEED_FILE_REFRESH_MS` (10 minutes), so a file someone else added, replaced or deleted shows without a stream (a file's content address does not expire); it MUST stop the timer when a read finds no files, when the feed is gone and when it closes, and MUST NOT start a second timer while one runs.
- **file-read-after-close-dropped**: A file list that lands after the feed has closed MUST NOT change the state or start the timer.

