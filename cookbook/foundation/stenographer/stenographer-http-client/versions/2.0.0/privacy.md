
- **Data handled**: Session metadata, conversation entries, AI interaction records and provider settings, all read from the local daemon. The client sends no provider secret: it has no call that posts the LLM provider registry, which Stenographer's daemon refuses on HTTP (test: test_9_r2_1_k_no_client_call_posts_the_provider_registry).
- **Storage**: None; the client keeps only the reconnect handlers, the last `uptime` and the poll task in memory.
- **Transmission**: Plain HTTP to the base URL the caller passes; nothing leaves the machine unless that URL points off it, and the client adds no authentication header.
- **Retention**: Not applicable: no data is kept after a call returns.

