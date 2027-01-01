
- **The caller passes every path.** Where a consumer installs the command and keeps its database is the consumer's, and a module that looked for them would need a rule per consumer.
- **Two error classes.** A caller can carry on without search when it is unavailable; a failure is a fault to report.
- **One process per call.** No process is kept running between calls.

