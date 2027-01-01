---
id: 8da824cf-e518-4cee-b897-3a8e17f9c32a
title: "Inbox State"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-09-24
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "State and transport logic for the direct-message inbox/thread and the notification list: a live-update channel with a shared poll fallback, pagination, and message dedupe."
platforms:
  - typescript
  - web
tags:
  - hub
  - messaging
  - notifications
  - direct-messages
  - real-time
depends-on: []
related: []
references:
  - packages/web/packages/messaging/src/hooks/use-dms.ts (adhsdk)
  - packages/web/packages/messaging/src/hooks/use-notifications.ts (adhsdk)
  - packages/web/packages/data/src/stream/index.ts (adhsdk)
  - packages/web/packages/auth/src/client.ts (adhsdk)
  - packages/web/packages/auth/src/tokens.ts (adhsdk)
  - packages/web/packages/auth/src/context.tsx (adhsdk)
approved-by: ""
approved-date: ""
---

# Inbox State

## Overview

This is the state and transport logic for the direct-message inbox, a single direct-message
thread, starting a direct message, the unread-count badge, and the notification inbox list. The
DM logic and the notification logic carry the same shape — state backed by a shared authenticated
request client, kept live over a shared live-connection transport, which authenticates over a
token carried by the connection itself plus a self-healing interval-and-window-focus poll
fallback. The notification logic additionally owns ONE process-wide "wake" channel — a single
refcounted live connection to the notification stream endpoint and a broadcast/subscribe pair —
that the DM logic reuses rather than opening its own parallel signal. It is headless **logic**
with no visual surface, so this recipe marks Appearance, States, and Accessibility not applicable
and carries the entire runtime contract in Behavioral Requirements, per the non-UI component
guidance this recipe was authored under.

## Behavioral Requirements

**Shared wake channel**

- **shared-stream-refcounting**: subscribing to the wake channel MUST open the single shared live
  connection to the notification stream endpoint only on the transition from zero to one
  subscriber, and unsubscribing MUST close that connection only on the transition from one
  subscriber back to zero; a second, third, or later subscriber MUST NOT open an additional
  connection.
- **local-change-broadcast**: broadcasting a wake signal MUST invoke every function currently in
  the subscriber set, synchronously and with no arguments.
- **wake-signal-carries-no-payload**: the shared connection's event and poll handling MUST both
  reduce to the same wake broadcast; a `notification` server event's payload MUST NOT be parsed,
  inspected, or passed to subscribers — receipt of the event is the entire signal; the wake
  payload itself is ignored.

**Unread count**

- **unread-count-fetch-on-mount-and-wake**: the unread-count state MUST issue `GET
  {API_BASE}/unread-count` once on mount and once on every subsequent wake delivered through the
  wake channel, and MUST set `count` to the resolved `count` field each time.
- **unread-count-preserved-on-failure**: a rejected `GET {API_BASE}/unread-count` MUST leave the
  previously set `count` unchanged; the unread-count state MUST NOT reset `count` to `0` or to any
  other value on a failed fetch.

**Notification inbox**

- **inbox-query-serialization**: building the inbox query string MUST set `status`, `read`,
  `page`, and `pageSize` query parameters only when the corresponding query field is provided,
  and MUST append one repeated `category=<c>` parameter per entry of the categories list, in that
  list's order; a query with every field omitted MUST serialize to the empty string.
- **inbox-status-left-to-backend-default**: when the `status` query field is not provided,
  building the inbox query string MUST omit the `status` parameter entirely rather than
  substituting a client-side default; this "defaults to the caller's inbox" on the backend, not
  in this logic.
- **inbox-fetch-per-query-and-nonce**: the notification inbox state MUST re-issue `GET {API_BASE}`
  (with the built query string appended when non-empty) whenever the built query string changes or
  a refetch or a mutation increments the internal reload counter, and MUST set `items`/`total`
  from the resolved `{ items, total, page, pageSize }` body on success.
- **inbox-stale-response-ignored**: if the query or reload counter changes again — or the state is
  torn down — before an in-flight `GET {API_BASE}` request resolves, the notification inbox state
  MUST NOT apply that request's resolution (success or failure) to `items`, `total`, `loading`, or
  `error`.
- **inbox-refetch-on-wake**: the notification inbox state MUST re-issue its fetch on every wake
  delivered through the wake channel, in addition to the query/counter-driven refetch above.
- **inbox-mutation-then-broadcast**: the mark-read, mark-unread, archive, trash, and read-all
  actions MUST each `POST` to a distinct path built from `{API_BASE}` (`/<id>/read`, `/<id>/unread`,
  `/<id>/archive`, `/<id>/trash`, and `/read-all` respectively, with `id` percent-encoded) and, on
  success, MUST broadcast a wake signal exactly once — refetching both this state's own list and
  every other mounted messaging state, including the unread count.
- **inbox-mutation-failure-leaves-list-untouched**: if a mutation's `POST` rejects, the
  notification inbox state MUST NOT broadcast a wake signal and MUST NOT modify `items` itself;
  the affected row remains exactly as it was before the call — correct rather than optimistic.

**DM conversation list**

- **dm-inbox-initial-window**: on mount, the DM conversation list state MUST request `GET
  {DM_BASE}?pageSize=100` (`DM_PAGE_SIZE`).
- **dm-inbox-window-growth-and-ceiling**: each call to the load-more action MUST increase the
  requested window by `DM_PAGE_SIZE` (100) up to a ceiling of `DM_MAX_LIMIT` (500) — the new window
  size is `min(current + 100, 500)`; the load-more action MUST NOT issue an offset-based follow-up
  request — the next refresh re-requests the single, larger window from
  `{DM_BASE}?pageSize=<newLimit>`.
- **dm-inbox-presence-merge**: for every chat row returned, the DM conversation list state MUST
  merge that row's `online`/`lastSeenAt` from a single `GET {PRESENCE_BASE}` call keyed by
  `chat.otherUserId`, falling back to `online: false, lastSeenAt: null` when no presence record is
  returned for that user id.
- **dm-inbox-presence-query-encoding**: the presence fetch MUST request `GET {PRESENCE_BASE}
  ?userIds=<enc(ids)>` where `ids` is the deduplicated, falsy-filtered list of `otherUserId`
  values joined with `,` and the ENTIRE joined string is percent-encoded as one unit — a comma
  inside the joined list is itself percent-escaped, not left literal.
- **dm-inbox-presence-failure-is-silent**: if the presence fetch rejects, the DM conversation list
  state MUST proceed with every chat's `online`/`lastSeenAt` defaulted to `false`/`null` rather
  than failing the whole load or surfacing an `error`.
- **dm-inbox-stale-response-discarded**: the DM conversation list state MUST track a generation
  counter, incremented on every new load and on teardown, and MUST discard (apply neither the
  success nor the failure branch of) any load whose generation is no longer the current one when
  it settles.
- **dm-inbox-refetch-on-wake**: the DM conversation list state MUST re-request its current window
  on every wake delivered through the wake channel.
- **dm-inbox-load-failure-keeps-last-good-list**: a rejected load MUST set `error` to a message but
  MUST NOT clear or replace the previously loaded `chats` array.
- **dm-inbox-has-more-computation**: `hasMore` MUST be `true` only when the loaded `chats.length`
  is less than the server-reported `total` AND the current window `limit` is still below
  `DM_MAX_LIMIT`; reaching the 500-row ceiling MUST report `hasMore: false` even if `total` is
  larger, since no request is made past that ceiling.

**A single DM thread**

- **dm-thread-null-chatid-clears-state**: when `chatId` is `null` or the empty string, the DM
  thread state MUST set `messages` to `[]` and `loading` to `false`, and MUST NOT issue any
  request or open any connection.
- **dm-thread-reset-on-chatid-change**: on every `chatId` change, the DM thread state MUST set
  `messages` to `[]` before loading the new thread, so no message from the previous chat is shown
  under the new one.
- **dm-thread-history-load-and-sort**: for a non-empty `chatId`, the DM thread state MUST request
  `GET {DM_BASE}/<enc(chatId)>/messages?pageSize=200` and MUST merge the returned `items`, sorted
  ascending by `seq`, into `messages`.
- **dm-thread-message-merge-dedupe**: every point where a message enters `messages` — the initial
  history load, the live stream, and the poll fallback — MUST go through the same merge step,
  which MUST discard an incoming message whose `id` already exists in the list and otherwise MUST
  append it and re-sort the full list ascending by `seq`.
- **dm-thread-sse-cursor-from-last-loaded-seq**: after the history load resolves, the DM thread
  state MUST open a live connection at `GET {DM_BASE}/<enc(chatId)>/stream?after=<afterSeq>`,
  where `afterSeq` is the `seq` of the last (highest) loaded message, or `0` when no messages
  were loaded.
- **dm-thread-malformed-frame-ignored**: a live-stream event whose `data` fails to parse as JSON
  MUST be dropped without updating `messages` and MUST NOT throw out of the event handler.
- **dm-thread-teardown-on-change-or-unmount**: on `chatId` change or unmount, the DM thread state
  MUST mark itself cancelled and MUST close the stream/poll handle, so neither the pending history
  fetch nor the connection can update state afterward.
- **dm-thread-send-merge-guarded**: the send action MUST merge its POST response into `messages`
  only when the `chatId` it was called for is still the current one; a send that settles after a
  `chatId` change MUST NOT update `messages`.
- **dm-thread-poll-fallback-refetch**: the poll fallback MUST re-request the same `GET
  {DM_BASE}/<enc(chatId)>/messages?pageSize=200` window and merge its `items` the same way as the
  initial load; a failed poll refetch MUST be swallowed, leaving `messages` unchanged.
- **dm-thread-send-noop-on-empty-or-missing-chat**: the send action MUST trim the message body
  and, when `chatId` is absent or the trimmed text is the empty string, MUST return without
  issuing any request.
- **dm-thread-send-client-message-id**: the send action MUST generate a `clientMessageId` using a
  random-UUID generator when one is available, and MUST otherwise generate one from the current
  timestamp and a random suffix, before `POST`-ing `{ body, clientMessageId }` to
  `{DM_BASE}/<enc(chatId)>/messages`.
- **dm-composer-reset-on-chatid-change**: the DM composer (the draft, the sending flag and the
  send error) MUST start empty for each `chatId`, so a draft typed in one conversation is never
  shown in, or sent to, another.
- **dm-composer-late-result-ignored**: a send that settles after `chatId` has changed MUST NOT
  clear the new conversation's draft, set its send error or clear its sending flag; the send
  itself still goes to the conversation it was started in.
- **dm-thread-send-merges-and-broadcasts**: on a successful send, the DM thread state MUST merge
  the server-returned message into `messages` via the same merge step and MUST broadcast a wake
  signal exactly once.
- **dm-thread-send-propagates-failure**: a rejected send request MUST propagate the rejection to
  the caller unchanged; the send action MUST NOT catch or convert it.
- **dm-thread-mark-read-request-shape**: the mark-read action MUST return without a request when
  `chatId` is absent, and otherwise MUST `POST` a literal `{}` JSON body to
  `{DM_BASE}/<enc(chatId)>/read` and then broadcast a wake signal exactly once.
- **dm-thread-ownership-comparison**: the ownership check MUST return `true` only when the
  caller's id (from the signed-in session) is non-null AND strictly equals `msg.senderUserId`; it
  MUST return `false` whenever the caller's id is `null`, regardless of `msg.senderUserId`.

**Starting a DM**

- **start-dm-request-shape**: the start-DM action MUST `POST { recipientId }` to `{DM_BASE}` and,
  on a successful response, MUST resolve to `{ chatId: res.id }`.
- **start-dm-forbidden-mapping**: the start-DM action MUST catch a typed HTTP error with status
  `403` and resolve to `{ forbidden: true }` instead of rejecting.
- **start-dm-other-errors-propagate**: any error other than a `403` typed HTTP error (including
  any other HTTP status or a network-level failure) MUST propagate out of the start-DM action as
  a rejection.

### Security

This is a security-relevant recipe: it transmits a bearer session credential, and the
live-connection path carries that credential in a URL rather than a header.

- **auth-delegated-to-shared-client**: every plain HTTP call in this recipe MUST go through the
  shared authenticated request client, which attaches `Authorization: Bearer <token>` from the
  stored access token; neither the DM logic nor the notification logic reads, stores, or attaches
  a token itself for its plain HTTP calls.
- **session-refresh-waterfall**: a `401` on any plain HTTP call in this recipe MUST trigger exactly
  one token refresh and one retried request, inherited unconditionally from the shared request
  client; a second `401` on the retry MUST propagate as a thrown typed HTTP error with `status:
  401`.
- **errors-carry-status-and-code**: any non-2xx response other than an unresolved `401` MUST cause
  the call to throw a typed HTTP error, carrying the response's HTTP status and, when the body
  supplies one, a machine-readable `code`.
- **sse-token-rides-the-query-string**: both the DM thread's live connection
  (`.../stream?after=...`) and the shared notification stream (`/api/notifications/stream`) MUST
  be opened with the live access token appended as an `access_token` query parameter, because the
  underlying live-connection transport cannot set a request header; this is a deliberate deviation
  from the header-based scheme every other call in this recipe uses.
- **sse-token-read-fresh-per-attempt**: the live-connection transport MUST read the stored access
  token on every connection attempt (the initial open and each retry after a hard close), not once
  at state-initialization time, so a token refreshed by the poll fallback's own requests is
  picked up on the next reconnect attempt.
- **no-stream-without-a-token**: the live-connection transport MUST NOT open a live connection when
  no access token is available; it MUST fall back to the interval-and-focus poll instead, which
  keeps retrying to open the connection on each tick.
- **poll-fallback-uses-the-bearer-header**: unlike the live-connection path, the poll fallback's
  own requests (the DM thread's refetch and the notification logic's wake-driven refetches) MUST
  carry the token via the `Authorization` header through the shared request client, not in the
  URL.
- **presence-visibility-is-server-gated**: the presence lookup's response is documented as
  reporting `{ online: false, lastSeenAt: null }` for a hidden or absent target; this recipe
  performs no visibility check of its own — the guarantee that real state never leaks is enforced
  entirely by the `/api/presence` backend.

## Appearance

Not applicable — this is the DM and notification data-and-transport layer, not a visual component.

## States

Not applicable — this is the DM and notification data-and-transport layer, not a visual component;
any loading/error/empty visual state is owned by the presentation components that consume these
hooks.

## Accessibility

Not applicable — this is the DM and notification data-and-transport layer, not a visual component.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| hub-domain-hooks-001 | shared-stream-refcounting | Two independent consumers each subscribe to the wake channel | Only one live connection (or poll timer) is created; unsubscribing one leaves the shared connection open |
| hub-domain-hooks-002 | shared-stream-refcounting | The last subscriber unsubscribes | The shared connection/poll handle is closed and the shared reference is cleared, so the next subscription reopens it |
| hub-domain-hooks-003 | local-change-broadcast | Two consumers each subscribe to the wake channel; a third piece of code broadcasts a wake signal | Both subscribed listeners are invoked with no arguments |
| hub-domain-hooks-004 | unread-count-fetch-on-mount-and-wake | The unread-count state initializes against a stub returning `{ unread_count: { count: 4 } }` | `count` resolves to `4` after the initial fetch, which is `GET /api/v1/notifications?include[]=unread_count&limit=1` |
| hub-domain-hooks-005 | unread-count-preserved-on-failure | `count` is `4`; the next unread-count request rejects | `count` remains `4`; no reset to `0` |
| hub-domain-hooks-006 | inbox-query-serialization | Building the inbox query with status `archived`, read `false`, limit `20`, startingAfter `n9` and categories `["a", "b"]` | Serializes to `/api/v1/notifications?status=archived&read=false&limit=20&starting_after=n9&category=a&category=b` |
| hub-domain-hooks-007 | inbox-status-left-to-backend-default | Building the inbox query with every field omitted | Requests `/api/v1/notifications` with no query string; no `status` key present; `hasMore` mirrors the page's `hasMore` |
| hub-domain-hooks-008 | inbox-stale-response-ignored | The notification inbox state is mounted; the query parameters change before the first `GET` resolves | The first request's resolution (success or failure) is never applied to `items`/`hasMore`/`error` |
| hub-domain-hooks-009 | inbox-mutation-then-broadcast | The mark-read action resolves for notification `"n1"` | `POST /api/v1/notifications/n1/read` is sent, then a wake signal fires exactly once |
| hub-domain-hooks-010 | inbox-mutation-failure-leaves-list-untouched | The archive action's `POST` rejects for notification `"n1"` | No wake signal is broadcast; `items` is unchanged; the action rejects with the failure |
| hub-domain-hooks-011 | dm-inbox-initial-window | The DM conversation list state mounts | `GET /api/v1/chats?type=direct&limit=100` is the first request |
| hub-domain-hooks-012 | dm-inbox-window-growth-and-ceiling | The load-more action is called while the server reports more rows | The window is a fixed 100 rows (the maximum the endpoint accepts): no wider request is sent and the request count does not grow |
| hub-domain-hooks-013 | dm-inbox-presence-merge | Chat rows for `otherUserId: "u1"` and `"u2"`; the presence response has no `u1` entry | `u1`'s `online` is `false` and `lastSeenAt` is `null`; `u2` carries its presence values |
| hub-domain-hooks-014 | dm-inbox-presence-query-encoding | `otherUserId`s `["a,b", "c"]` | The presence request is `/api/v1/presence?user_ids=<percent-encoding of "a,b,c">&limit=100`, with every comma escaped |
| hub-domain-hooks-015 | dm-inbox-presence-failure-is-silent | The presence `GET` rejects while the chats `GET` succeeds | `chats` still resolves, every row defaulted to `online: false, lastSeenAt: null`; no `error` is set for this reason |
| hub-domain-hooks-016 | dm-inbox-stale-response-discarded | Two loads are in flight; the older one resolves after the newer one | The older resolution is discarded; `chats` reflects only the newer response |
| hub-domain-hooks-017 | dm-inbox-load-failure-keeps-last-good-list | `chats` already holds two rows; the next `GET` rejects | `chats` still holds the same two rows; `error` is set to a message |
| hub-domain-hooks-018 | dm-inbox-has-more-computation | The server reports more rows than the 100-row window returned | `hasMore` is `false` (window ceiling reached) despite the server's own `hasMore` |
| hub-domain-hooks-019 | dm-thread-null-chatid-clears-state | The DM thread state initializes with `chatId: null` | `messages` is `[]`, `loading` is `false`; no request is issued and no live connection is opened |
| hub-domain-hooks-020 | dm-thread-history-load-and-sort | History response items in seq order `[3, 1, 2]` | `messages` resolves sorted ascending as seq `[1, 2, 3]`, from `GET /api/v1/chats/c1/messages?limit=100` |
| hub-domain-hooks-021 | dm-thread-message-merge-dedupe | A live-stream event delivers a message whose `id` matches one already in `messages` | `messages` length is unchanged; no duplicate row is added; a message with a new id is appended |
| hub-domain-hooks-022 | dm-thread-sse-cursor-from-last-loaded-seq | History load's last item has `seq: 42` | The live connection is opened at `/api/v1/chats/c1/stream?after=42` for the `message` event |
| hub-domain-hooks-023 | dm-thread-malformed-frame-ignored | A live-stream event whose `data` is not valid JSON | `messages` is unchanged; no exception escapes the handler |
| hub-domain-hooks-024 | dm-thread-teardown-on-change-or-unmount | `chatId` changes from `"c1"` to `"c2"` while `"c1"`'s history fetch is still pending | The `"c1"` fetch's resolution, once it arrives, is ignored; only `"c2"`'s connection is opened, and it is closed on unmount |
| hub-domain-hooks-025 | dm-thread-send-noop-on-empty-or-missing-chat | The send action is called with `"   "` on an open thread | No `POST` is issued and no wake signal fires; the returned promise resolves with no side effect |
| hub-domain-hooks-026 | dm-thread-send-client-message-id | The send action is called with `"hi"` in an environment with no random-UUID generator available | The POST body's `client_message_id` matches the timestamp-plus-random-suffix fallback shape, not a UUID |
| hub-domain-hooks-027 | dm-thread-mark-read-request-shape | The mark-read action is called on chat `"c1"` | `POST /api/v1/chats/c1/read` is sent with body `{}`; a wake signal fires once |
| hub-domain-hooks-028 | dm-thread-ownership-comparison | The caller's id is `null`; `msg.senderUserId` is `""` | The ownership check returns `false`; with a signed-in caller it is `true` only for that caller's own id |
| hub-domain-hooks-029 | start-dm-forbidden-mapping | `POST /api/v1/chats` responds `403` | The start-DM action resolves to `{ forbidden: true }`, not a rejection; on success it resolves `{ chatId }` |
| hub-domain-hooks-030 | start-dm-other-errors-propagate | `POST /api/v1/chats` responds `500` | The start-DM action's returned promise rejects with a typed HTTP error, status `500` |
| hub-domain-hooks-031 | session-refresh-waterfall | Any plain HTTP call in this recipe first responds `401`; refresh succeeds | Exactly one retried request is sent with the new token; a `401` on that retry throws a typed HTTP error, status `401` — owned by the shared authenticated request client, not these hooks |
| hub-domain-hooks-032 | sse-token-rides-the-query-string | The live-connection transport opens the DM thread's live connection with a current access token `"tok"` | The constructed live-connection URL ends in `access_token=tok` — owned by the shared live-connection transport, not these hooks |
| hub-domain-hooks-033 | thread-message-bleed-on-chatid-switch | The send action is called for `chatId = "c1"`; before the POST resolves, `chatId` changes to `"c2"` | `messages` contains no message with `chatId` `\"c1\"` after the POST resolves; the send action resolves without error |
| hub-domain-hooks-035 | dm-composer-reset-on-chatid-change | A draft `"hi Alice"` typed for `chatId` `"c1"`; `chatId` then changes to `"c2"` | The draft is `""` for `"c2"` |
| hub-domain-hooks-036 | dm-composer-late-result-ignored | A send for `"c1"` is in flight; `chatId` changes to `"c2"` and `"hi Bob"` is typed; the `"c1"` send then resolves (and, in a second case, rejects with 403) | The draft stays `"hi Bob"`, with no send error and `sending` false |
| hub-domain-hooks-034 | dm-thread-reset-on-chatid-change | `chatId` `"c1"` loads one message; `chatId` then changes to `"c2"`, whose history load returns no messages | `messages` is `[]` for `"c2"`; the `"c1"` message is not shown |

## Edge Cases

- **Null and empty input — `chatId`**: `dm-thread-null-chatid-clears-state` above; a `null` and an
  empty-string `chatId` are treated identically — MUST.
- **Null and empty input — send body**: `dm-thread-send-noop-on-empty-or-missing-chat` above; a
  body that is empty or all whitespace after trimming MUST NOT be sent.
- **Null and empty input — presence ids**: the presence lookup MUST return an empty map without
  issuing any request when its deduplicated, falsy-filtered id list is empty.
- **Null and empty input — inbox categories**: an absent or empty categories list MUST produce
  no `category=` query parameters at all, per `inbox-query-serialization`.
- **Boundary values — DM window ceiling**: `dm-inbox-window-growth-and-ceiling` and
  `dm-inbox-has-more-computation` above; the window never exceeds 500 rows and `hasMore` reports
  `false` once it does, even if more rows exist server-side — 500 is the ceiling the backend also
  caps at.
- **Boundary values — DM thread window**: neither the initial load nor the poll fallback in the
  DM thread state requests more than `pageSize=200`, and the state exposes no further-back
  pagination for thread history (unlike the conversation list's load-more action); a thread with
  more history than the current window simply never surfaces it through this state — a fact, not
  a gap, since no history-paging action exists to fail.
- **Concurrent access — DM conversation list**: `dm-inbox-stale-response-discarded` above; the
  generation counter guarantees only the most recently issued load's result is ever applied.
  Concurrent execution here is single-threaded, so the check-and-increment on the generation
  counter cannot itself race.
- **Concurrent access — DM thread history vs. live stream**: the live connection is opened only
  after the history load resolves, cursored at the last loaded `seq`; the connection is a
  cursor-based replay (`after=<seq>`), not a from-now push, so a message sent by another
  participant during the gap between the history response and the connection opening is still
  delivered once the connection connects.
- **Concurrent access — send during a thread switch**: see the
  `thread-message-bleed-on-chatid-switch` edge case below.
- **Error states — plain HTTP failure**: any plain HTTP call's rejection propagates as a thrown
  typed HTTP error (or a plain error for a non-HTTP failure); each piece of state that exposes an
  `error` field sets it from the error's message, and each direct caller action (send, mark-read,
  the mutations, start-DM) lets the rejection propagate to the caller instead.
- **Error states — malformed live-stream frame**: `dm-thread-malformed-frame-ignored` above.
- **Error states — presence fetch failure**: `dm-inbox-presence-failure-is-silent` above.
- **Offline or disconnected state**: the poll fallback (interval + window-focus) is the only
  reconnection behavior this recipe relies on; nothing here checks a live network-connectivity
  signal or queues a send/mutation for retry once connectivity returns — a send issued while
  offline simply rejects with a network-level failure and is not retried or queued by this recipe.
- **No timeout**: no call in this recipe sets a deadline or cancellation signal; a
  reachable-but-unresponsive backend leaves that call pending indefinitely.
- **No cancellation**: no exposed action (send, mark-read, the mutations, load-more, start-DM)
  accepts a cancellation signal; a caller cannot cancel an in-flight call through this state.
- **No retry beyond the 401 waterfall**: every plain HTTP call issues exactly one request (plus,
  on a `401`, the single inherited refresh-and-retry); nothing in this recipe retries a network
  failure or a non-401 error status, and no exponential backoff exists anywhere in this recipe —
  the poll fallback is a fixed interval, not a backoff schedule.
- **thread-message-bleed-on-chatid-switch**: if the send action is still pending when `chatId`
  changes, its resolved message is dropped rather than merged into the newly displayed thread
  (`dm-thread-send-merge-guarded`), and the new thread starts from an empty `messages` list
  (`dm-thread-reset-on-chatid-change`). The message is still stored server-side and appears when
  the original chat is opened again. The mark-read action needs no guard: it updates no thread
  state, only the server's read cursor for the chat it was called for.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `DM_BASE` | module constant, `"/api/chat/dms"` | fixed | Not injectable; every DM request path is built as `${DM_BASE}/...`. |
| `PRESENCE_BASE` | module constant, `"/api/presence"` | fixed | Not injectable; the presence fetch's only base path. |
| `API_BASE` (notification logic) | module constant, `"/api/notifications"` | fixed | Not injectable; every notification request path is built from it. |
| `DM_PAGE_SIZE` | module constant, `100` | fixed | The initial DM conversation window and the increment the load-more action grows it by. |
| `DM_MAX_LIMIT` | module constant, `500` | fixed | The DM conversation window's hard ceiling; the load-more action clamps to it. |
| `chatId` (DM thread state) | `string \| null` (caller parameter) | none — required | The DM chat to load and stream; `null`/empty clears state and issues no request. |
| `recipientId` (start-DM action) | `string` (caller parameter) | none — required | The target user id; sent verbatim in the `POST` body. |
| query parameters (notification inbox state) | `status?`, `categories?`, `read?`, `page?`, `pageSize?` | `{}` | Serialized into the query string; an omitted field is left out of the query string entirely, not defaulted client-side. |
| `pollIntervalMs` (inherited from the shared live-connection transport) | number (ms) | `20 000` (shared transport default) | Neither the DM logic nor the notification logic passes its own value; both use the shared transport's fixed default. |

## Deep Linking

Not applicable: this logic registers no URL scheme, route, or navigation target of its own; it is
data-and-transport state consumed by a separate presentation layer that owns any deep-linking
concern.

## Localization

This logic reads from and writes to no localization catalog; every hardcoded string below is a
plain English literal authored directly in this recipe's source, stated here as fact rather than
as a gap:

| String Key | Default (en) | Context |
|-----------|---------------|---------|
| — | `Failed to load conversations` | The DM conversation list state's fallback `error` message when the rejected load's error has no message |
| — | `Failed to load messages` | The DM thread state's fallback `error` message when the history load rejects without an error instance |
| — | `Failed to load notifications` | The notification inbox state's fallback `error` message when the rejected fetch's error has no message |

Every other error message a caller can observe from this logic (a typed HTTP error's message, or
one produced by the shared request client's own `204`-body check) originates outside this recipe
and is not authored here.

## Accessibility Options

Not applicable: this logic renders no UI and responds to none of Reduce Motion, Increase Contrast,
or Differentiate Without Color.

## Feature Flags

Not applicable: this logic reads no feature-flag key and performs no flag-gated branch of any
kind.

## Analytics

Not applicable: this logic contains no analytics or event-emission call.

## Privacy

- **Data collected**: this recipe does not originate personal data of its own; it reads and writes
  message content (the message body field), notification records (including an arbitrary
  key-value payload and an optional actor id), and presence facts (`online`, `lastSeenAt`) for the
  ids the caller supplies.
- **Storage**: none held by this logic beyond in-memory state for the lifetime of the mounted
  component; nothing is written to persistent browser storage, a database, or a file by this
  logic.
- **Transmission**: yes, on every call. Plain HTTP calls carry the bearer credential in the
  `Authorization` header via the shared authenticated request client; the two live connections
  instead carry that same credential as an `access_token` URL query parameter, per
  `sse-token-rides-the-query-string` — a distinct exposure surface (URLs can reach server access
  logs, browser history, and intermediate proxies in ways a header does not) that this recipe
  records as a documented fact, not a change it makes.
- **Retention**: none retained by this logic after the response or event it produced is applied to
  state; whatever the backend itself retains is outside the scope of this recipe.

## Logging

Not applicable: this logic contains no logging call of any kind — every caught error here (the
presence fetch, the poll-fallback refetches, a malformed live-stream frame) is discarded silently,
with no diagnostic output anywhere in this recipe.

## Platform Notes

- **React/Web** (source platform): `packages/web/packages/messaging/src/hooks/use-dms.ts` and
  `use-notifications.ts` hold the hooks, and `use-dm-composer.ts` the composer `DmThread` mounts; both build on `authedJson`/`authedRequest`/`AuthHttpError`
  from `@adh-sdk/auth/client`, `useAuth` from `@adh-sdk/auth`, and the shared
  `connectSse`/`SseHandle` from `@adh-sdk/data/stream` — the one live-connection transport
  every real-time consumer in the web app now shares, per that package's own top-of-file comment.
  The live connection is a browser `EventSource`, which cannot set a request header — the reason
  its access token rides the URL query string instead; the client-generated message id uses
  `crypto.randomUUID()` when available, falling back to a `Date.now()`-based string.
- **SwiftUI**: model `DmMessage`, `DmChatSummary`, `PresenceView`, `DmConversation`, and
  `Notification` as `Codable, Hashable, Sendable` structs; port each hook to an `@Observable` (or
  `ObservableObject`) type whose `async` methods mirror `send`/`markRead`/`loadMore`/mutation calls,
  backed by `URLSession` for plain requests and `URLSession.bytes(for:)` (or a small SSE-framing
  helper over it) for the two live streams, since Foundation has no built-in `EventSource`
  equivalent; the token-in-query quirk MUST be preserved deliberately if parity with the web client
  is the goal, or flagged as a divergence if the port instead sends it as a header-equivalent the
  platform's stream transport supports.
- **AppKit / UIKit**: no direct UI dependency exists in either source file; a macOS/iOS messaging
  surface would consume the ported hooks through an injected data-source/view-model object exposing
  the same fields (`chats`, `messages`, `loading`, `error`, `hasMore`, …) rather than calling
  `URLSession` from a view controller directly.
- **Compose**: model the wire rows as `@Serializable` Kotlin `data class`es and each hook as a
  `ViewModel` exposing `StateFlow`s, backed by Ktor's or OkHttp's SSE support for the two live
  streams and coroutine `suspend fun`s for the plain calls; Ktor's client-side SSE plugin removes
  the need to hand-roll a poll fallback, though preserving this recipe's self-healing behavior
  exactly would still require one.
- **WinUI 3**: a .NET port would model the wire rows as `record`s attributed for
  `System.Text.Json`, and each hook as a class exposing `Task`-returning methods built on
  `HttpClient`, attaching `Authorization: Bearer <token>` the way `authedFetch` does and refreshing
  on a `401` the same one-retry way; `HttpClient` has no native SSE client, so the two live streams
  would need a package such as `LaunchDarkly.EventSource` or a hand-rolled reader over a streamed
  `HttpResponseMessage`, with an `ObservableCollection`/`INotifyPropertyChanged`-based
  view-model layer standing in for the `useState` calls this recipe's hooks use to hold `messages`
  and `chats` — this is the platform with the least existing prior art in this repo for both the
  refresh-and-retry contract and the token-in-query stream pattern, so a WinUI 3 port needs to
  build the equivalent of both `authedFetch` and `connectSse`, not just these two hooks.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/messaging/src/hooks/` | confirmed (1.2.2) |

## Design Decisions

**Decision**: the shared wake channel opens exactly one `/api/notifications/stream` connection,
refcounted across every mounted messaging hook, rather than each hook opening its own.
**Rationale**: the source's own comment in `use-notifications.ts` states this directly — a page
with the header bell, the DM list, and an open inbox previously held two to three duplicate wake
connections before this refactor; refcounting on a module-level `Set` keeps one connection alive
exactly as long as at least one hook needs it.
**Approved**: pending

**Decision**: the DM conversation list grows a single window (`loadMore` widening one `pageSize`
request) instead of accumulating separate offset pages.
**Rationale**: the source's own comment explains this keeps each fetch "one consistent snapshot" —
accumulating offset pages independently would let a chat that reorders between page fetches
(`updated_at`-sorted) produce a duplicate or dropped row across the page boundary.
**Approved**: pending

**Decision**: the presence fetch failing is treated as "assume everyone offline" rather than
failing the whole conversation-list load.
**Rationale**: the source's own comment on `fetchPresenceMap` calls this out explicitly as
best-effort, because a transient presence-service blip must not blank the entire DM inbox; this
recipe records that asymmetry (the chats list is essential, presence is decorative) as intentional.
**Approved**: pending

**Decision**: the DM thread's live connection and the shared notification stream's connection both
carry their access token in the URL query string instead of a header, unlike every other request
in this recipe.
**Rationale**: both source files say so directly; this recipe documents the resulting exposure
difference under Security and Privacy rather than treating it as an oversight to silently correct.
Platform scope: Web — this is the browser `EventSource`'s own platform limitation (it cannot set
request headers); a live-connection client on another platform that can set a header need not
replicate this deviation.
**Approved**: pending

**Decision**: a send that settles after a `chatId` switch is dropped from local state instead of
merged into the newly displayed thread, and a `chatId` change clears `messages` first.
**Rationale**: `messages` is one array not partitioned by chat id, so without the guard a message
sent in one chat appeared under another during a fast switch, and without the reset the previous
chat's messages stayed in the new thread. A ref holding the current `chatId` is the smallest guard;
the dropped message is not lost, because the server stored it and the original chat's history
load returns it. `markRead` stays unguarded because it changes no local thread state.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-enforce-all-access-control-server-side ([adc.guideline.implementing.security.authorization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2609037a-fb89-4b49-88b0-7e4295e5d6f6)) | passed | Security |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |
| must-reconnect-with-backoff ([adc.guideline.implementing.networking.real-time-communication](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2e317c68-384d-46b8-b3b3-0bcc6602e545)) | partial | Access Patterns |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | partial | Access Patterns |
| must-define-offline-behavior ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Access Patterns |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | passed | Access Patterns |
| should-back-off-with-full-jitter ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Access Patterns |
| must-set-connection-and-read-timeouts ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | Access Patterns |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes: both files contain zero JSX or DOM code — they export hooks and
plain functions consumed by a separate presentation layer. `must-unit-test-business-logic` is `partial`:
`hooks/__tests__/use-notifications.test.ts` and `hooks/__tests__/use-dms.test.ts` cover 32 of the 34
conformance vectors with passing tests. Vectors `hub-domain-hooks-031` (401 refresh waterfall) and
`-032` (`access_token` query parameter) belong to the shared `authedFetch` and `connectSse`
transport and are skipped. `should-return-typed-errors` is
`partial`: every plain HTTP failure either throws (`AuthHttpError`/`Error`) or lands in an exposed
`error` field, but several catches (`fetchPresenceMap`, the SSE malformed-frame handler, and both
poll-fallback refetches) discard the error with no signal at all beyond a silent fallback.
`should-enforce-all-access-control-server-side` passes: `startDm`'s `403`-to-`forbidden` mapping and every route's
participant-scoping are enforced entirely by the backend per the source's own "Backend contract"
comments; neither file performs a client-side permission check. `must-require-tls-1-2-minimum` is `partial`:
neither file controls TLS itself (deployment-level, unverifiable from this checkout), and the
SSE-token-in-query-string design is a documented deviation from the header-based scheme the rest of
this recipe uses, per `sse-token-rides-the-query-string`. `must-reconnect-with-backoff` is `partial`:
`connectSse` defines explicit, self-healing reconnection (live retry plus interval-and-focus poll),
but with no exponential backoff or jitter — a fixed poll interval only. `must-paginate-collection-endpoints` is
`partial`: the DM conversation list and the notification inbox both support pagination
(`pageSize`/`page`, and the DM list's growing-window `loadMore`), but the DM thread exposes no
further-back paging for message history. `must-define-offline-behavior` is `partial`: the poll fallback
degrades gracefully across a connectivity blip, but neither file checks `navigator.onLine` or
queues a `send`/mutation issued while offline. `must-handle-documented-error-codes` passes: every documented
status this recipe's own backend-contract comments describe (`401`, `403`, `204` where relevant) is
handled explicitly, and every other non-2xx status surfaces as a typed `AuthHttpError`.
`should-back-off-with-full-jitter` fails: no call in either file retries a failure with backoff of any kind
beyond the single inherited `401` refresh-and-retry. `must-set-connection-and-read-timeouts` fails: no call sets a
deadline or `AbortSignal`. `should-make-operations-safe-to-repeat` passes: `mergeMessage`'s id-based dedupe makes a
duplicate delivery (the SSE stream and a `send`'s own POST response both resolving the same row) a
no-op, and `send` generates a `clientMessageId` intended for server-side idempotency per the
source's own comment. `must-degrade-gracefully` passes: a dead SSE stream downgrades to polling, a
failed presence fetch downgrades to "assume offline," and a failed list refresh keeps the last good
data — none of the three crashes the hook or blanks the UI.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-11-16 | Mike Fullerton | The DM composer starts empty for each conversation and ignores a send that settles after a switch |
| 1.2.1 | 2026-10-04 | Mike Fullerton | Design Decisions keep the Decision / Rationale / Approved triple; each decision's platform line is folded into its rationale. |
| 1.2.0 | 2026-10-04 | Mike Fullerton | Resolve open-question markers against the code; restate unimplemented behavior as current behavior with pending Decisions. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to adh/hub/messaging/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
| 1.0.0 | 2026-09-24 | Mike Fullerton | Initial creation |
