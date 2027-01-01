
One request that measures a saved Claude credential's quota, one reading of its reply, and one burn-rate formula. Anthropic reports a subscription's 5-hour and 7-day usage only in the `anthropic-ratelimit-unified-*` headers of a real completion, so the probe asks for one token of output and reads the headers.

Two callers use it, and neither has a copy of its own:

- **The daemon** (`AccountQuotaProbe`, in the database recipe [adhsdk.ingredient.data.storage.database](cookbook:ea580796-8b16-4832-b11d-ad3cae991ecd)). It keeps its cache, its network retry, its last-good-reading rule and its synchronous send on its own queue.
- **`claude-accounts usage`**, through `ClaudeInProcessTransport` ([adhsdk.ingredient.foundation.claude-accounts.claude-accounts-command](cookbook:762008bf-160b-4b64-abc5-c317a382ce90)). It measures in its own process, with Stenographer neither installed nor running.

There are three pieces:

- `ClaudeQuotaProbe`: builds the request, judges the reply, and words a failure.
- `ClaudeQuotaBurnRate`: the burn-rate function, its window widths and its 1 percent threshold.
- `ClaudeQuotaMeasurer`: gets a working token for each saved credential and probes each one once, for the standalone tool. The daemon does not use it.

The reading itself is `AccountQuotaReadingDTO`, and its header parsing belongs to Status Line DTOs ([adhsdk.ingredient.foundation.sessions.wire.status-line-dt-os](cookbook:94bac7a5-3fc6-463d-86d1-7c59350cd7cb)). Refreshing a saved login belongs to the engine ([adhsdk.ingredient.foundation.claude-accounts.claude-account-engine](cookbook:50bc989e-11ef-4580-883c-364e294583db)).

