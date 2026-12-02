
- **Data collected**: None. The client collects nothing of its own.
- **Storage**: The reads are held in memory in the toolkit's react-query cache, keyed by tenant; nothing is written to storage by this client.
- **Transmission**: Every call is an authenticated request to the backend's Sites routes through `authedJson` or `authedRequest`, with `cache: "no-store"` so no response is kept by the browser's HTTP cache.
- **Retention**: Not applicable. Deleting a site or a data document is the backend's act; the client only asks for it.

