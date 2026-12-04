
Not applicable — this is a data and cache-invalidation module with no visual surface, not a visual component. Its runtime state is one module-level record of open watch handles per tenant id and slug (`liveWatches`), each holding its client, its prefixes and the time of its stream's latest `ready` (cleared while the stream is down), plus, per watch, whether it is open; the transport's own live or polling state belongs to the shared stream helper.

