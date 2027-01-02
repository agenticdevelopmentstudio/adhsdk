
- **A library with an entry function, and a thin executable.** A test runs the whole command in its own process with a fake embedder, and a native tool can call the command without starting one.
- **`status` reports a model that does not load instead of failing.** Its caller is asking what state things are in, and the model's failure is part of the answer.
- **A value that starts with `--` is a missing value.** Otherwise `--db --ids` would create a database file named `--ids`.
- **The input is the whole of what the database should hold.** The caller never says what to remove, and a run that was interrupted is repaired by running it again.
- **Everything is checked before anything is written.** A half-applied input would remove documents the caller still has.
- **A stdin that cannot be read is a failure of its own.** Read as the end of the input, it would tell `index` to remove every document that comes after it.
- **An unwritten answer has an exit code of its own.** The input, the model and the database may all be good and `index` may have done its work, so none of the other codes would be true. An event that cannot be written is only dropped, because the answer and the exit code do not depend on it.
- **Texts are split outside the transaction.** Splitting counts the tokens of every passage, which took more than a minute for 38 MB with a real model. A transaction that long keeps every other writer out, and the engine's database ends it at its deadline, at the same place in every run.
- **One row per entry, its fields as JSON.** A field then needs no column and no declaration, an entry with no field is still an entry, and `position` gives the order back. A condition on fields runs over the table through SQLite's `json_each`. One row per field, with an index on the value, finds entries faster but was measured at over three times the size and fifty times the time to write, for 32,000 entries of five fields that the JSON form filters in about 30 milliseconds.
- **The entries reference the engine's documents.** Whatever removes a document through a connection that enforces foreign keys removes its entries too.
- **The documents and the entries of a hit are chosen by one condition.** The same SQL text picks the documents inside the engine's search and the entries the hit carries, so both follow the same rules. The two reads are separate, so an `index` that commits between them can still make them differ (Edge Cases).
- **An unknown key is refused, on an index line as on a query line.** Otherwise a misspelled `where` would widen an answer, a misspelled `entries` would replace the held entries with none, and a misspelled `content` would keep the old text, and nobody would see it.
- **The engine's order for short lists is not used.** Combined mode always fuses by reciprocal rank, because it has more than two lists. The engine offers that only for lists of more than 10, which is why each is read to at least 20.
- **Fused by the bytes of the `id`.** The engine fuses by a Swift string, which would take two `id`s that differ only in Unicode normalization for one document.

