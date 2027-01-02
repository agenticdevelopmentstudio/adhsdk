
- **The caller passes every path.** Where a consumer installs the command and keeps its database is the consumer's, and a module that looked for them would need a rule per consumer.
- **Two error classes.** A caller can carry on without search when it is unavailable; a failure is a fault to report.
- **One process per call.** No process is kept running between calls.
- **The ids are checked though the command promises them.** A caller pairs each result with its query by place, and a result paired with the wrong query would look like an answer.
- **The documents and the queries are read before the command starts.** `run_command` writes stdin on a thread of its own, and a generator that reads a SQLite connection cannot run on another thread than its connection's. It costs the memory of the whole input, which the command holds too.

