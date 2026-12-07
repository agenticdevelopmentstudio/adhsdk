
- **Decision**: The feed is module-scoped and shared per key, ref-counted, not owned by each component.
  **Rationale**: Two components on one site cost one stream and one first load, as `../projects/live.ts` does; the key, not the target object, names the feed so a caller that builds a new object each render keeps one subscription.
  **Approved**: pending

- **Decision**: The feed is `ready` once the site and data are in; the tails and file list follow and set their own flags.
  **Rationale**: The page paints sooner, and a failure of the tails or files is not the site's: the stream's `ready`, a resync or a poll repairs it, so `logsLoaded` and `filesLoaded` are set on failure too and a renderer can tell "not read yet" from "empty".
  **Approved**: pending

- **Decision**: Only the site's own 404 means the site is gone; a log stream that 404s is dropped, a file list that 404s is empty, and a 404 from any other read asks the site.
  **Rationale**: A missing stream or file list is a fact about that part, not about the site; deciding "gone" from one read would flash a gone site for a part that was removed.
  **Approved**: pending

- **Decision**: A failed first load shows `error` and retries with backoff (2 s doubling to 60 s), and again at once on a stream `ready` or a poll.
  **Rationale**: The page can show a failure and recover without a reload; the backoff keeps a down backend from being hit every 2 s, and the stream or poll is already a signal that the backend may be back.
  **Approved**: pending

- **Decision**: Changes are coalesced over 150 ms before they are published.
  **Rationale**: A log stream catching up or several data keys changing at once would otherwise render once per event; 150 ms is the window `../projects/live.ts` uses, so both feeds settle alike.
  **Approved**: pending

- **Decision**: A `ready` is caught up to by reading what is past the cursors it carries, and the data and file list are read again unless the feed's read began after the `ready` arrived.
  **Rationale**: The stream carries cursors only for the site and the tails; the data and files have none. A read that began after the `ready` was taken with the stream already listening, so no change can have fallen between the two; a read of unknown start (a cached one) or an earlier start cannot make that claim. A reconnect the browser makes on its own brings a new `ready`, which is how events lost during it are recovered. The order is kept by counting `ready`s rather than by timestamps: a millisecond clock cannot tell a read that began just before a `ready` from one that began just after it in the same millisecond, and calling it held would skip the read that recovers a change.
  **Approved**: pending

- **Decision**: A `ready` that arrives before the first load finishes is kept and caught up to afterwards.
  **Rationale**: The stream usually opens before the first load returns, when there is nothing to compare its cursors against.
  **Approved**: pending

- **Decision**: A manager's feed reads the site and data through the toolkit query cache, first paint through `read` and every later read through `fetch`.
  **Rationale**: A list's hover prefetch or the Data topic's read serves the first paint and the site is read once; later reads must be fresh because a stale cached answer would hide the change the read was made to find, and they are written back so the cache stays current.
  **Approved**: pending

- **Decision**: A `data` event marks the cached data stale (`dataChanged`) and does not refetch it.
  **Rationale**: An open Data topic re-reads on its next mount or focus; refetching once per event of a burst would be waste, since the event already carries the new value.
  **Approved**: pending

- **Decision**: A key the stream changed while a data read was in flight keeps the stream's value.
  **Rationale**: The read began before the event, so its answer for that key is older than the event's.
  **Approved**: pending

- **Decision**: The file list is refetched every 10 minutes while files exist.
  **Rationale**: A file's bytes are read by `id` from a content address that does not expire, so nothing lapses; without a stream (poll mode) this read is the only thing that picks up a file someone else added or replaced.
  **Approved**: pending

- **Decision**: Refetches that fail other than by 404 are dropped and left to the next event or poll.
  **Rationale**: A background refresh that fails must not turn a showing page into an error; the next event, reconnect or poll repairs it. The cost is that such a failure is invisible to the renderer and the code does not log it.
  **Approved**: pending

- **Decision**: Data reads are ordered by when they began: each takes a per-site sequence number, and only the read that began last writes its answer.
  **Rationale**: The wire shape of the data response carries no revision to compare, as the site read's does, so the order the reads began is the only order the client knows. Dropping an older answer costs nothing when the newer one lands; when the newer one fails, the held data stays until the next poll, `ready` or resync, which is how any failed refetch is handled. Serialising the reads instead would delay a catch-up behind a slow poll.
  **Approved**: pending

