
- **Null and empty input**: no saved credentials sends nothing (`measure-nothing-saved`). A saved record with no token sends nothing and says so (`token-none`).
- **Partial replies**: a window with a percentage and no reset, or no status, MUST keep the percentage and leave the missing field absent. Without a reset it has no burn rate.
- **Malformed headers**: a utilization that is not a finite number gives no percentage, and a reset in milliseconds is converted, both as Status Line DTOs specifies. A malformed value MUST NOT stop the other window's reading.
- **Boundary values**: exactly 1 percent elapsed and a reset equal to `now` MUST both give a rate; one second before the first, or one second after the second, gives none. A login whose access token expires at this very second counts as having time left, as the engine's lifetime rule says.
- **Over quota**: a utilization of 1.05 MUST read 105 percent, and its rate is not capped.
- **A token that dies between preparing and probing**: the probe answers 401 and the reading says `token invalid or expired`. The next `usage` refreshes it.
- **A 403 that is not about the token**: Cloudflare can answer 403 before the API sees the request. It reads `token invalid or expired` like any 403, as the daemon has always said; naming the user agent is what keeps it from happening.
- **Offline or disconnected state**: every reading carries the transport or refresh error's text, the measurement MUST still complete, and `measuredAt` is set because a round ran.
- **Lock not available**: a lock that times out while one login is being prepared is that credential's error text. A lock that refuses the listing itself refuses the whole `usage`, as the command recipe says.
- **Concurrent access**: two `usage` runs each send their own probes. Two that find the same expired login refresh it once: the engine re-reads the record under the lock, so the second finds the new pair.
- **Cancellation**: a cancelled measurement's unfinished probes end as failed readings. A refresh that already answered is stored by the engine first.
- **An old reading**: a stored rate belongs to the instant it was measured. A view that draws a pace between measurements MUST call the shared function with its own `now`, because the elapsed share moves while the stored rate does not.

