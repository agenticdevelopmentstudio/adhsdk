
Not applicable — this is a data and cache-invalidation module with no visual surface, not a visual component. Its runtime state is one module-level count of open watches (`liveWatchers`) and, per watch, whether it is open; the transport's own live or polling state belongs to the shared stream helper.

