
- **A library with an entry function, and a thin executable.** A test runs the whole command in its own process with a fake embedder, and a native tool can call the command without starting one.
- **`status` reports a model that does not load instead of failing.** Its caller is asking what state things are in, and the model's failure is part of the answer.
- **A value that starts with `--` is a missing value.** Otherwise `--db --ids` would create a database file named `--ids`.
- **The input is the whole of what the database should hold.** The caller never says what to remove, and a run that was interrupted is repaired by running it again.
- **Everything is checked before anything is written.** A half-applied input would remove documents the caller still has.
- **One row per entry, its fields as JSON.** A field then needs no column and no declaration, an entry with no field is still an entry, and `position` gives the order back. A condition on fields runs over the table through SQLite's `json_each`. One row per field, with an index on the value, finds entries faster but was measured at over three times the size and fifty times the time to write, for 32,000 entries of five fields that the JSON form filters in about 30 milliseconds.
- **The entries reference the engine's documents.** Whatever removes a document through a connection that enforces foreign keys removes its entries too.
- **The documents and the entries of a hit are chosen by one condition.** The same SQL text picks the documents inside the engine's search and the entries the hit carries, so the two cannot disagree.
- **A query line with an unknown key is refused, where an index line's is not read.** A misspelled `where` would otherwise widen the answer and nobody would see it.
- **The engine's order for short lists is not used.** Combined mode always fuses by reciprocal rank, because it has more than two lists. The engine offers that only for lists of more than 10, which is why each is read to at least 20.
- **Fused by the bytes of the `id`.** The engine fuses by a Swift string, which would take two `id`s that differ only in Unicode normalization for one document.

