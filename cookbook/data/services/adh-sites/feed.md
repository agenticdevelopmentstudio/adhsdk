---
id: 4d686478-3afb-4f20-8d3d-b41bdeba2415
title: "ADH Site Feed"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-12-03
modified: 2027-01-01
author: mfullerton
copyright: 2026 mfullerton
license: MIT
summary: "One site's live feed: site, data, log tails and file URLs, shared per target, kept current by the site's event stream with a poll fallback."
platforms:
  - typescript
  - web
tags:
  - site
  - stream
  - cache
depends-on:
  - 0fcd16c1-a8da-4184-b63f-97b68ed6378d
related:
  - 8d7e497a-7d39-4cff-a094-11d3950ed43a
references: []
approved-by: ""
approved-date: ""
---

# ADH Site Feed

## Overview

`feed.ts` in `@adh-sdk/data/adh-sites` is one site's live feed: the site and its document, its data keys, its log tails and its file URLs, loaded once and kept current by the site's event stream (the backend's `lib/sites/siteStreamWatch.ts`). A renderer reads it through `useSiteFeed(target)`; a non-React caller uses `subscribeToSiteFeed` and `readSiteFeed`.

The feed is module-scoped and shared per target. The first subscriber to a key loads the site and opens the stream; the last one to leave closes it, so two components on one site cost one stream. Changes land in a working copy at once and are published to subscribers after a 150 ms coalescing window, so a burst of events settles into one render.

The first load is two reads, the site and its data. The feed is `ready` as soon as both are in, so a page can paint; the log tails and the file list load after it and set `logsLoaded` and `filesLoaded`. A manager's feed reads the site and data through an injected `SiteFeedCache` (in the hub, the toolkit query client under `adhSitesKeys.site` and `adhSitesKeys.data`), so a list's hover prefetch or the Data topic's read serves the first paint and the site is read once. With no stream available the feed polls.

The reads it makes (`fetchSite`, `fetchSiteData`, `fetchSiteLogStreams`, `fetchSiteLogLines`, `fetchSiteFiles`, `siteBasePath`, `siteReadIsAuthed`) are in `site-client.ts`, and the wire shapes (`AdhSiteRecord`, `AdhSiteLogLine`, `AdhSiteDataResponse`, `AdhSiteTarget`, the `AdhSiteStream*` payloads, `ADH_SITE_STREAM_EVENTS`, `ADH_SITE_STREAM_CLOSING_EVENTS`) are in `wire.ts`; the manager-side calls are the sibling [adhsdk.ingredient.data.services.adh-sites.manage-client](cookbook:8d7e497a-7d39-4cff-a094-11d3950ed43a). The stream transport `connectSse` (`../stream`) opens the stream, reopens it and drives the poll; this ingredient names only what it asks of it.

## Behavioral Requirements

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

## Appearance

Not applicable — this is a data feed and its hook, not a visual component.

## States

Not applicable — this is a data feed and its hook, not a visual component.

## Accessibility

Not applicable — this is a data feed and its hook, not a visual component.

## Conformance Test Vectors

Vectors name the test in `packages/web/packages/data/src/adh-sites/__tests__/feed.test.ts` they come from; a vector with no test is traced to the named function in `feed.ts`.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| feed-001 | feed-key-manager | `siteFeedKey({ kind: 'manager', ecosystemId: 'eco_1', slug: 'status' }, false)` and with `true` (test: "reads a manager through the ecosystem route, token or not" and the manager suite) | `manager:eco_1/status` both times |
| feed-002 | feed-key-visitor | `siteFeedKey({ kind: 'visitor', owner: 'acme', slug: 'status' }, true)` then `false` | `visitor:acme/status:in`, then `visitor:acme/status:anon` |
| feed-003 | one-feed-per-key, last-unsubscribe-closes | Subscribe twice to one visitor key, unsubscribe once, then the second | One stream is opened and one site read made; after the first unsubscribe the stream is open; after the second the stream is closed and `readSiteFeed(key)` is the loading state (source: `subscribeToSiteFeed`) |
| feed-004 | first-subscriber-owns-cache, cache-for-manager-only | Subscribe a visitor feed passing a cache (test: "never uses a cache for a visitor's feed") | `status` `ready`; `cache.site.read` and `cache.data.read` never called; the reads went to the network |
| feed-005 | default-snapshot | `readSiteFeed` for a key with no feed | `status` `loading`, `site` null, `data`, `logs`, `files` empty, `error` null, `logsLoaded` and `filesLoaded` false |
| feed-006 | hook-null-target | `useSiteFeed(null)` (source: `useSiteFeed`) | The loading state; no read is made and no stream is opened |
| feed-007 | hook-key-names-feed, hook-signed-in-in-key | Render `useSiteFeed` twice with new equal target objects, then with a token appearing (source: `useSiteFeed`) | One subscription across the equal renders; the token moves the hook to the `:in` feed |
| feed-008 | hook-manager-cache | Render `useSiteFeed` for a manager target (source: `useSiteFeed`, `managedSiteFeedCache`) | The feed's cache is `managedSiteFeedCache(client, tenant, target)`; a visitor target is given no cache |
| feed-009 | coalesce-window, no-op-update-publishes-nothing | Emit a `log` event with lines already held, then three `data` events inside 100 ms (source: `publish` and `update`) | The first schedules no publish; the three publish once, 150 ms after the first, and a listener is called once |
| feed-010 | first-load-paints-on-site-and-data, tails-and-files-follow | Hold the stream list and file reads open (test: "is ready once the site and data are in, before the tails and the file list") | `status` `ready`, `data` `{ a: 1, b: 2 }`, `logsLoaded` false, `filesLoaded` false; releasing the stream list gives `logs.build` seqs 1, 2, 3 and `logsLoaded` true with `filesLoaded` still false; releasing the files sets `filesLoaded` true |
| feed-011 | first-load-error-state, retry-backoff | The site route answers 500 (test: "shows error and retries after 2s, doubling each time up to 60s") | `status` `error`, `error` non-empty; the site is read again after 2 s, 4 s, 8 s, 16 s, 32 s, then every 60 s, never at 59.999 s of a wait |
| feed-012 | first-load-success-clears-error, retry-backoff | The site fails once, then answers (test: "moves to ready on the first retry that succeeds, and stops retrying") | After the 2 s retry `status` `ready`, `error` null, `site.id` `site_1`, `data` `{ a: 1, b: 2 }`; no further site reads in the next 120 s |
| feed-013 | retry-now-on-connect-or-poll | The site fails; then window focus on a polling feed (test: "retries at once on a poll, without waiting for the backoff") | `status` `ready`, `error` null, `/data` read twice in all (the poll read everything again) |
| feed-014 | retry-now-on-connect-or-poll | The site fails; then a stream `ready` (test: "retries at once on a stream ready, without waiting for the backoff") | `status` `ready`; no site read for the next 120 s because the backoff was cancelled |
| feed-015 | first-load-single-flight | The site read is held open after a failed first load; two `ready` events arrive (test: "does not start a second load while one is in flight") | The site is read twice in all; releasing the read gives `status` `ready` |
| feed-016 | site-404-gone | The site route answers 404 (test: "marks the feed gone on the site's own 404, and does not retry") | `status` `gone`; one site read after 120 s; the stream is closed while the feed is still subscribed (test: "closes the stream on the site's own 404, while the feed is still subscribed") |
| feed-017 | other-first-load-404-retries | `/data` answers 404 at first, then 200 (test: "treats a 404 on the data in the first load as a failure to retry, not a gone site") | `status` `error` first, then `ready` after the 2 s retry |
| feed-018 | stream-list-404-first-load, tails-and-files-failure-not-the-site's | `/logs` answers 404 (test: "paints without the tails when the stream list 404s on the first load") | `status` `ready`, `logsLoaded` true, `logs` `{}` |
| feed-019 | log-stream-404-dropped | Feed is ready with `build` held; `/logs/build` answers 404 and `resync` arrives (test: "drops a log stream that 404s and keeps the site") | `logs` has no `build`; `status` stays `ready` |
| feed-020 | log-stream-404-dropped | `/logs/build` answers 404 on the first load (test: "drops a log stream that 404s on the first load, and still loads") | `status` `ready`, `logs` has no `build` |
| feed-021 | files-404-empty | Files held, then `/files` answers 404 and a `file` event arrives (test: "reads a file list that 404s as no files") | `files` `{}`, `status` `ready`, the site read once in all |
| feed-022 | files-404-empty, tails-and-files-failure-not-the-site's | `/files` answers 404 on the first load (test: "loads with no files when the file list 404s on the first load") | `status` `ready`, `files` `{}`, `filesLoaded` true |
| feed-023 | other-404-asks-site | `/data` answers 404, then `resync` (test: "asks the site when another read 404s, and stays ready when the site is there") | The site is read a second time; `status` `ready` |
| feed-024 | other-404-asks-site, gone-on-closing-event | `/data` and the site answer 404, then `resync` (test: "marks the feed gone when another read 404s and the site then 404s too") | `status` `gone` |
| feed-025 | later-failures-wait | Feed ready; `/data` answers 500; a `resync` arrives (source: `refresh`) | `status` stays `ready`, `error` stays null, no timer is scheduled, `data` is unchanged |
| feed-026 | manager-first-paint-from-cache, later-reads-fresh-and-written-back | Subscribe a manager with a fake cache, then emit `ready` with no streams (test: "takes the first paint from a cached read, then reads anew on a ready") | `status` `ready`, `data` `{ cached: true }`, `cache.site.read` and `cache.data.read` each called once, no network read of the site or data; after the `ready`, `cache.data.fetch` called once and `cache.site.fetch` not called |
| feed-027 | data-changed-notified, data-event-applies | Manager feed ready; `data` event `{ key: 'cached', deleted: true }` (test: "tells the cache when the stream changes a key") | `cache.dataChanged` called once; `data` `{}` |
| feed-028 | stream-connection | Open an anonymous visitor feed (test: "opens the public stream anonymously for a visitor with no token") | The stream url is `/api/public/sites/acme/status/stream`; `logs.build` seqs 1, 2, 3; `files` `{}` |
| feed-029 | ready-before-load-is-kept, catch-up-site, catch-up-tails | Hold `/logs` open, emit `ready` for revision 2 and `build` `lastSeq` 5, release (test: "keeps a ready that beats the first load and catches up to it when the load lands") | No site read and no `after=3` tail read before release; after release the site is read twice in all and `/logs/build?after=3&limit=1000` is requested |
| feed-030 | catch-up-tails | Ready feed holds `build` to seq 3; `ready` lists `build` 3, `deploy` 2, `empty` 0 (test: "reads the tail of a stream it holds no lines of when its lastSeq is past 0") | `/logs/deploy?limit=500` requested, no `empty` read, no `build` read after seq 3; `logs.deploy` seqs 1, 2 |
| feed-031 | catch-up-data-and-files, catch-up-site, reconnect-reads-again | Ready feed; data and files change on the backend; `ready` with an unchanged revision (test: "reads the data and the file list again on each ready") | `/data` and `/files` each read twice; `data` `{ a: 9 }`; `files` `{ 'b.txt': 'https://files/b' }`; the site read once, even when the first load's reads began in the same millisecond as the `ready` arrived |
| feed-032 | catch-up-data-and-files, first-load-single-flight | The site fails at first, then a `ready` retries the load (test: "does not read the data or files again for a ready its reads began after") | `status` `ready`; `/data` read twice in all, `/files` once |
| feed-033 | ready-records-time, catch-up-data-and-files | A manager feed whose data came from `cache.data.read`, then `ready` (test: the manager first-paint test above) | The data is read again through `cache.data.fetch`, because a cached read's start is unknown |
| feed-034 | log-merge | Held `build` seqs 1, 2, 3; `log` event with seq 3 text `again` and seq 4 (test: "drops a log seq it already holds") | seqs 1, 2, 3, 4; seq 3's text stays `line 3` |
| feed-035 | log-merge | `mergeSiteLogLines({ build: [seq 1..1000] }, 'build', [seq 1001])` and with seq 1 only (source: `mergeSiteLogLines`) | First result holds seqs 2 to 1001 (1000 lines); second returns the same `logs` object |
| feed-036 | log-merge, log-event-merges | Held seqs 5, 6; lines seqs 4 and 7 arrive; and a `log` event with `lines` not an array (source: `mergeSiteLogLines`, `onStreamEvent`) | Result is seqs 4, 5, 6, 7; the malformed event changes nothing |
| feed-037 | data-event-applies | Ready feed with `{ a: 1, b: 2 }`; `data` event `{ key: 'a', deleted: true }` (test: "removes a key on a deleted data event") | `data` `{ b: 2 }` |
| feed-038 | data-event-beats-read-in-flight | A `data` event sets `a` to 9 while a `resync` data read that answers `a: 1` is held open (source: `loadData`, `dataTouched`) | After the read lands `data.a` is 9; after no read is in flight the touched record is empty |
| feed-039 | file-event-refetches | `file` event after files held (test: "reads a file list that 404s as no files") | `/files` is read again |
| feed-040 | site-event | Held site revision 1 state `active`; `site` event `{ state: 'inactive', revision: 1 }`, then `{ state: 'inactive', revision: 2 }` (source: `onStreamEvent`) | The first sets `site.state` `inactive` with no read; the second reads the site |
| feed-041 | resync-reads | `resync` on a ready feed (test: "drops a log stream that 404s and keeps the site") | `/data` and `/logs` are read, and each stream's newest 500 lines |
| feed-042 | gone-on-closing-event | `unavailable` event (test: "marks the feed gone on unavailable") | `status` `gone`; the stream is closed; a later `data` event changes nothing |
| feed-043 | older-site-never-wins | A site answer at revision 3 is held; an answer at revision 2 lands (source: `loadSite`) | `site` stays at revision 3 |
| feed-044 | poll-reads | Hard-close the stream, then focus the window (test: "polls each tail after the last seq it holds") | `/logs/build?after=3&limit=1000` is requested; the site and data are read; `/files` is not read by the poll, since the first load's read of it answered |
| feed-045 | file-refresh-interval, file-read-after-close-dropped | Files held, advance 10 minutes; then a read of `/files` landing after the last unsubscribe (source: `startFileRefresh`, `loadFiles`) | `/files` is read again at 10 minutes; the late answer changes no state and starts no timer |
| feed-046 | data-event-applies, log-event-merges, site-event | `data` event with no string `key`, `log` event with no string `stream`, and unparseable `site` text (source: `parse`, `onStreamEvent`) | Each is ignored; the state is unchanged |
| feed-047 | listeners-walked-from-copy, coalesce-window | A listener unsubscribes itself during a publish (source: `publish`) | The other listeners are still called once |
| feed-048 | poll-reads, tails-and-files-failure-not-the-site's | The first load's `/files` answers 500; hard-close the stream; `/files` now answers; focus the window twice (test: "reads the file list on a poll until a read of it answers, then leaves it to the file timer") | The first poll reads `/files`; the second does not |
| feed-049 | resync-reads, tails-and-files-failure-not-the-site's | The first load's `/files` answers 500; `/files` now answers with `a.txt`; `resync` (test: "reads the file list on a resync when the first read of it failed") | `files` `{}` after the first load, then `{ 'a.txt': 'https://files/a' }` |
| feed-050 | data-read-ordering | A `ready`'s data read held open; a second `ready`'s data read answers `{ a: 'new' }`; then the first answers `{ a: 'old' }` (test: "drops an older data read that lands after a newer one began") | `data` `{ a: 'new' }` after the second, and still `{ a: 'new' }` after the first lands |
## Edge Cases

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

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `target` | `AdhSiteTarget` or null | required | A manager (`ecosystemId`, `slug`) or a visitor (`owner`, `slug`); `useSiteFeed(null)` reads nothing |
| `signedIn` | `boolean` | `isSiteReaderSignedIn()` | `subscribeToSiteFeed` only: which visitor route and stream to use; `useSiteFeed` reads it itself |
| `cache` | `SiteFeedCache` or null | `null` | `subscribeToSiteFeed` only: the manager's cached reads; ignored for a visitor |
| `onChange` | `() => void` | required | `subscribeToSiteFeed` only: called after each coalesced publish |
| `SITE_FEED_COALESCE_MS` | number | 150 | The window over which changes are published as one |
| `SITE_FEED_TAIL_LINES` | number | 500 | Lines read per stream on the first load and on a resync |
| `SITE_FEED_MAX_LINES` | number | 1000 | Lines kept per stream; also the `limit` of a read after a seq |
| `SITE_FEED_FILE_REFRESH_MS` | number | 600000 | The file list's refetch period while files exist |
| `SITE_FEED_RETRY_MS` | number | 2000 | The wait before the first retry of a failed first load |
| `SITE_FEED_RETRY_MAX_MS` | number | 60000 | The longest wait between first-load retries |

Injected dependencies: the stream transport `connectSse` (its default poll cadence, `DEFAULT_SSE_POLL_INTERVAL_MS`, 20 seconds, is used because the feed passes none), the site reads in `site-client.ts`, the toolkit query client and tenant id (`useToolkitQueryClient`, `useTenantId`) for `useSiteFeed`'s cache, and `isNotFound` from `../http`.

## Deep Linking

Not applicable: the feed defines no app URL; it reads backend routes under `siteBasePath`.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| none (English literal) | The site could not be loaded. | `error` when a first load fails with an error that has no message |

Other error text is the failure's own message, passed through unchanged.

## Accessibility Options

Not applicable: the feed renders no UI.

## Feature Flags

Not applicable: the feed reads no flag.

## Analytics

Not applicable: the feed emits no events.

## Privacy

- **Data collected**: None of its own. It holds a site's record, data values, log lines and file records (each file's id, path, type and size, never its bytes) for the renderer.
- **Storage**: In memory only, in a module-scoped registry keyed by feed key; a manager's site and data are also held by the toolkit query cache through `SiteFeedCache`. Nothing is written to browser storage by this module.
- **Transmission**: A manager's and a signed-in visitor's reads and stream carry the credential; a signed-out visitor's reads and stream carry none (`anonymous` is set when `siteReadIsAuthed` is false). The transport sends the token for an authenticated stream in the stream URL's query string, because an event stream cannot set a header. A file's bytes are not read by the feed: the renderer reads them by `id` from the content route, with the reader's credential unless the site is public and active.
- **Retention**: Until the last subscriber leaves, when the feed's entry is deleted; the query cache's own retention governs a manager's cached site and data.

## Logging

Not applicable: the feed contains no logging call; failures reach the renderer as `status` and `error`, or are dropped as described under Behavioral Requirements.

## Platform Notes

- **SwiftUI**: Write the feed as an `@Observable` `SiteFeedStore` keyed by the feed key, held in a registry actor so it is shared per key, with a reference count for subscribers. Read with `URLSession` async functions; open the stream with `URLSession.bytes(for:)` and parse `text/event-stream` lines (there is no `EventSource`), reconnecting with a backoff of your own and falling back to a `Task` loop with `Task.sleep` for polling, with the token in a header rather than the query string. Coalesce with a debounced `Task` of 150 ms before assigning the published value; merge log lines into a sorted array; use `AsyncStream` to deliver events. The 404 handling maps to a thrown error carrying `HTTPURLResponse.statusCode`.
- **Compose**: Write the feed as a repository holding a `MutableStateFlow` per key in a `ConcurrentHashMap`, with a reference count from `callbackFlow`/`shareIn(WhileSubscribed)`. Read with Retrofit or Ktor `suspend` calls, open the stream with OkHttp `EventSources` (okhttp-sse) and fall back to a `delay` loop for polling; coalesce with `sample(150)` or `debounce`. Back the first paint with a cache such as Store or a `Mutex`-guarded map, and run the file refresh as a `delay(600_000)` loop in the flow's scope. Merge log lines with a `sortedBy` and `takeLast(1000)`.
- **React/Web**: Source is TypeScript in `packages/web/packages/data/src/adh-sites/feed.ts`, exported from `@adh-sdk/data/adh-sites`. `useSiteFeed` is `useSyncExternalStore` over a module-scoped `Map` of entries, with `IDLE` as the server snapshot and a ref holding the target so the key names the feed. Timers are `setTimeout` and `setInterval`; the stream is `connectSse` (`../stream`) over the browser's `EventSource`, which reconnects on its own and brings a new `ready`. Tests are Vitest with `EventSource` replaced by a fake class through `vi.stubGlobal`, `fetch` stubbed, and fake timers for the backoff and refresh.
- **AppKit / UIKit**: Share the `URLSession` client and store with SwiftUI, deliver changes to views with Combine `@Published` or `NotificationCenter` posts after a 150 ms `Timer`/`DispatchSourceTimer` debounce, and run polling and the file refresh from `Timer` on the main run loop while a window is key.
- **WinUI 3**: Write the feed as a singleton `SiteFeedService` holding a `ConcurrentDictionary<string, SiteFeedEntry>` with a reference count per entry, exposing the state through a view model (CommunityToolkit.Mvvm `ObservableObject`, `[ObservableProperty]` for `Status`, `Site`, `Error`, `LogsLoaded`, `FilesLoaded`, and `ObservableCollection` or immutable dictionaries for `Data`, `Logs`, `Files`) with `INotifyPropertyChanged` raised on the UI thread through `DispatcherQueue.TryEnqueue` after a 150 ms `DispatcherQueueTimer` coalescing window. Read with `HttpClient` and `System.Text.Json` (`JsonSerializer.DeserializeAsync`), treating `HttpResponseMessage.StatusCode == HttpStatusCode.NotFound` as `isNotFound`; open the stream with `HttpClient.GetStreamAsync` and `StreamReader.ReadLineAsync` over `text/event-stream` (there is no built-in `EventSource`; a `System.Net.ServerSentEvents` `SseParser` is the nearest), sending the bearer in an `Authorization` header instead of the query string, and reconnect and poll from a `PeriodicTimer` or `Task.Delay` loop. Run the file refresh as a 10-minute `PeriodicTimer`, cancel every read with a `CancellationTokenSource` cancelled when the last subscriber leaves (the source has no abort), and run the first-load retry as `Task.Delay` with the doubling delay capped at 60 s. Keep the query-cache role in an `IMemoryCache` or the view model's own store.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookr implements <uuid|rdid> <location> --platform <p>` and `cookr confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/data/src/adh-sites/feed.ts` | confirmed (1.0.0) |

## Design Decisions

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

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | access-patterns |
| must-reconnect-with-backoff ([adc.guideline.implementing.networking.real-time-communication](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2e317c68-384d-46b8-b3b3-0bcc6602e545)) | passed | access-patterns |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

The feed's job is the live state of one site; the reads are in `site-client.ts`, the stream transport in `../stream`, the cache wiring in `use-managed-sites.ts` and nothing in it renders, so separation of concerns passes. Vitest covers the first paint and the flags, the backoff, every 404 case, the keep-and-catch-up `ready`, the manager cache, and the poll's tail read, but the `site` event's state patch, the 1000-line cap, the file refresh interval, the last-unsubscribe teardown and `useSiteFeed` itself have no test beside the feed, so unit-test coverage is partial. Errors are not swallowed on the first load (they set `error` and retry) but a later refetch that fails other than by 404, and a failed tail or file list on the first load, are dropped by design, so explicit error handling is partial; data reads are ordered by when they began (`data-read-ordering`). The first load retries with a doubling backoff capped at 60 s, the stream reconnects through the browser and the poll path reopens it, a manager's reads go through the query cache, and a missing stream falls back to polling, so retry, reconnection, caching and graceful degradation pass.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-07 | Mike Fullerton | Phase 7: the file list is refetched to show other clients' changes, not to renew presigned URLs; the feed holds file records, read by id |
