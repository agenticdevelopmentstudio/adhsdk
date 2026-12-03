'use client'

// The shared SSE transport: read the access token (EventSource can't set an
// Authorization header, so it rides the query string), open the stream, listen for one
// event, and fall back to an interval + window-focus poll when there's no live channel.
//
// It lives in `data` rather than in a feature because a live stream is a READ of the
// backend, the same as every client in this package — it began in `@adh-sdk/messaging`
// when the inbox and DMs were its only callers, and moved down here the moment Projects
// needed one too. A feature importing a transport from another feature is the shape this
// avoids; the messaging hooks now import it from here and nothing else changed.
//
// It is SELF-HEALING: the poll fallback keeps trying to (re)open SSE with a freshly
// read token, so it recovers from BOTH (a) a first mount that happens before the token
// is written (post-login) — the old per-hook code latched onto polling for the session
// — and (b) an access token that expires mid-session (the reconnect 401s → CLOSED →
// poll → a poll tick refreshes the token and re-opens live SSE). Each caller supplies
// only its url, event name, payload handler and poll action (SRP).

import { apiUrl, isTokenExpired, readAccessToken, refreshAccessToken } from '@adh-sdk/auth/client'

/** Default poll cadence (ms) for the SSE fallback — one place, every caller. */
export const DEFAULT_SSE_POLL_INTERVAL_MS = 20_000

/** A live SSE connection (or its poll fallback); `close()` tears down everything. */
export interface SseHandle {
  close(): void
}

export interface ConnectSseOptions {
  /** Stream URL WITHOUT the token — the helper appends `?access_token=` / `&access_token=`. */
  url: string
  /**
   * The SSE event name(s) to listen for (e.g. 'message', 'notification').
   *
   * A list, for a stream that says more than one kind of thing on one connection — shipr's
   * run log interleaves `line`, `state` and `end`, and those are three facts about one run,
   * not three streams. Splitting them across three EventSources would open three connections
   * to one route and give the log three independently-reconnecting cursors.
   */
  event: string | readonly string[]
  /** Called with each event's raw `data` string and the event NAME that carried it; the
   *  caller parses as needed. Single-event callers can ignore the second argument. */
  onEvent: (data: string, event: string) => void
  /**
   * Event name(s) after which the stream is OVER and must not be reopened.
   *
   * A server that closes after its terminal frame looks, to EventSource, exactly like a
   * dropped connection: the browser reconnects, the server replays the terminal frame and
   * closes again, and a finished run becomes a reconnect loop that never ends. Naming the
   * terminal event lets the handle close itself instead — the caller still sees the frame
   * first, because the payload is delivered before the teardown.
   */
  closeOn?: string | readonly string[]
  /**
   * Fallback action, run on window focus while polling, and on the interval tick too unless
   * {@link pollOnInterval} is `false`.
   */
  onPoll: () => void
  /**
   * Whether the interval tick calls `onPoll`. Defaults to `true`, so every existing caller is
   * unchanged. When `false`, the tick only retries opening the stream (the self-healing path)
   * and `onPoll` runs on window focus alone: for a caller whose poll is costly and whose stream
   * carries the changes, a catch-up on focus is enough and a timer-driven refetch is waste.
   *
   * With no `onPoll` on the tick, nothing on the timer refreshes the access token any more (the
   * poll's `authedJson` used to, on its 401). So when `false`, a tick whose stored token has
   * EXPIRED refreshes it first (`refreshAccessToken`, the refresh `authedJson` runs) and only then
   * retries the stream; an unexpired token, or one with no readable expiry, is retried as is.
   */
  pollOnInterval?: boolean
  /**
   * Called each time the live stream errors: a transient drop the browser will reconnect from
   * (the server's periodic close, a network blip) as well as a permanent close that drops to the
   * fallback. Between this call and the stream's next frame nothing is being delivered, so a
   * caller that treats its data as kept current by the stream stops doing so here.
   */
  onDisconnect?: () => void
  /** Fallback poll cadence (ms); defaults to {@link DEFAULT_SSE_POLL_INTERVAL_MS}. */
  pollIntervalMs?: number
  /**
   * Open the stream with NO token, for a route that serves anyone (a public site's visitor
   * stream). The token is never read and never appended, and the stream opens at once rather
   * than waiting for a login that may never come. Polling starts only when `EventSource` is
   * missing or the stream reaches CLOSED, and each poll tick retries the stream, as the token
   * path does. Leave it unset for every authenticated stream.
   */
  anonymous?: boolean
}

/**
 * Open a token-in-query SSE stream listening for `event` (or every name in it), with a self-healing poll
 * fallback (on the interval tick unless `pollOnInterval` is `false`; window focus always polls). Returns a handle whose `close()` removes the listener, clears the poll
 * timer/focus handler and closes the stream. A no-op on the server (no `window`).
 */
export function connectSse(opts: ConnectSseOptions): SseHandle {
  if (typeof window === 'undefined') return { close() {} }
  const pollIntervalMs = opts.pollIntervalMs ?? DEFAULT_SSE_POLL_INTERVAL_MS
  const pollOnInterval = opts.pollOnInterval ?? true

  let closed = false
  let source: EventSource | null = null
  let pollTimer: number | null = null
  let focusHandler: (() => void) | null = null

  const names: readonly string[] =
    typeof opts.event === 'string' ? [opts.event] : opts.event
  const terminal = new Set<string>(
    opts.closeOn == null
      ? []
      : typeof opts.closeOn === 'string'
        ? [opts.closeOn]
        : opts.closeOn,
  )

  // One listener object rather than one closure per name, so add/remove stay symmetrical
  // however many names there are: `handleEvent` receives the event, and `type` is the name
  // the browser dispatched it under.
  const handler: EventListenerObject = {
    handleEvent(event: Event) {
      opts.onEvent((event as MessageEvent).data, event.type)
      if (terminal.has(event.type)) teardown()
    },
  }

  const listen = (s: EventSource) => {
    for (const name of names) s.addEventListener(name, handler)
  }
  const unlisten = (s: EventSource) => {
    for (const name of names) s.removeEventListener(name, handler)
  }

  // Everything `close()` does, callable from inside the listener — a terminal frame ends
  // the stream for the same reasons the caller's own `close()` does.
  const teardown = () => {
    closed = true
    if (source) {
      unlisten(source)
      source.onerror = null
      source.close()
      source = null
    }
    stopPolling()
  }

  const stopPolling = () => {
    if (pollTimer != null) {
      window.clearInterval(pollTimer)
      pollTimer = null
    }
    if (focusHandler) {
      window.removeEventListener('focus', focusHandler)
      focusHandler = null
    }
  }

  // Try to open the live stream with the CURRENT token; returns whether one is now open.
  // Reading the token fresh each attempt is what makes reconnect-after-expiry and
  // open-after-late-login both work.
  const openSse = (): boolean => {
    if (closed || source) return source != null
    if (!('EventSource' in window)) return false
    let streamUrl: string
    if (opts.anonymous) {
      // A public stream: no token to read, none to wait for.
      streamUrl = apiUrl(opts.url)
    } else {
      const token = readAccessToken()
      if (!token) return false
      const sep = opts.url.includes('?') ? '&' : '?'
      streamUrl = `${apiUrl(opts.url)}${sep}access_token=${encodeURIComponent(token)}`
    }
    const s = new EventSource(streamUrl)
    listen(s)
    // Only a permanent close (CLOSED) triggers the fallback — e.g. a 401 on reconnect
    // once the token expired. A transient blip (CONNECTING) is left to the browser's
    // own auto-reconnect. On a hard close, drop to polling; a poll tick will re-open.
    s.onerror = () => {
      opts.onDisconnect?.()
      if (s.readyState !== EventSource.CLOSED) return
      unlisten(s)
      s.onerror = null
      s.close()
      if (source === s) source = null
      startPolling()
    }
    source = s
    return true
  }

  // A refresh started by a tick, so the next ticks wait for it rather than start another.
  let refreshing = false

  const startPolling = () => {
    if (closed || pollTimer != null) return
    focusHandler = opts.onPoll
    window.addEventListener('focus', focusHandler)
    pollTimer = window.setInterval(() => {
      if (pollOnInterval) opts.onPoll()
      if (source || refreshing) return
      // With no poll on the tick, nothing else refreshes an expired token: refresh it here, then
      // retry. Reopening with the expired one would 401 and close again on every tick.
      if (!pollOnInterval && !opts.anonymous && isTokenExpired(readAccessToken())) {
        refreshing = true
        void refreshAccessToken()
          .catch(() => null)
          .finally(() => {
            refreshing = false
            if (!closed && !source && openSse()) stopPolling()
          })
        return
      }
      // The poll (authedJson) refreshes the token; try to upgrade back to live SSE.
      if (openSse()) stopPolling()
    }, pollIntervalMs)
  }

  // Prefer live SSE; poll when there's no token / EventSource yet (a poll tick retries).
  if (!openSse()) startPolling()

  return { close: teardown }
}
