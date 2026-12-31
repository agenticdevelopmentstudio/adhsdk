
- **A ledger table, not `PRAGMA user_version`.** A file has one `user_version`, and a tool that already keeps its schema version there would be disturbed by a second writer. A ledger row per namespace lets several tools share a file.
- **One ledger table with a `namespace` column**, where the Swift stores have one table per store: a namespace is then a value, never part of a table's name.
- **One row per applied migration**, not one row per namespace: the row holds when each migration was applied, and the version is the highest row.
- **The helper commits migrations; nothing else in the package commits.** A migration that is half applied and uncommitted when a process stops would be lost with the rest of the caller's transaction; committing each one makes the schema a fact before any write depends on it.
- **A migration is a function, not SQL text.** A table rebuild needs code between its statements, and running SQL text needs `executescript`, which commits.
- **A savepoint detects a migration that ended the transaction.** The helper opens `SAVEPOINT` before the migration and releases it after; the release fails when the migration committed or rolled back, whatever it did next. Whether it committed is told by its ledger row, written before it ran: a transaction SQLite rolled back by itself takes that row with it, and a commit leaves it in the file.
- **No pragma on open.** The first consumer sets none today, and a pragma such as `journal_mode=WAL` changes the file for every other tool that opens it.
- **A 60 second lock timeout by default.** The first consumer runs a long writer beside short readers, and the module's 5 second default failed there.
- **The clock is a function for migrations.** One call may apply several migrations, and each records the time of its own turn.
