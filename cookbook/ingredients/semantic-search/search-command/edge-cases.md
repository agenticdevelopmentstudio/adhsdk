
- **The database's directory does not exist**: exit 4; the command makes no directory.
- **The file is not a SQLite database**: exit 4.
- **A model path that does not exist**: status-model-failure for `status`, index-model-failure for `index`, and search-model-failure for a `search` that needs the model.
- **A run at a terminal**: `status` does not wait for input (status-ignores-stdin).
- **A `content` that is an empty string**: it is text, not an omitted one. A document whose text is blank is held with no passage, and is unchanged when the next run gives the same text.
- **Two field names in one entry that differ only in Unicode normalization** (one precomposed, one decomposed): refused (keys-once). Two such `id`s are two documents (unique-ids).
- **Two runs of `index` on one database at once**: they are not kept apart. Each commits what it has, and one may exit 4, as it does when a document it found unchanged has another text by the time it stores the entries. The next run that has the database to itself brings it in line with its own input.
- **Several runs that open one new database file at once**, or one run on a file that another process has write-locked while its journal is missing or empty, or while it is not in WAL mode (status-opens): each goes on once it gets the lock, and exits 4 when it does not get it in the time the opener gives it. The busy timeout is five seconds, and the wait can be longer than that (open-retries-busy in `cookbook/data/storage/database`).
- **`search` while `index` runs**: a query sees what has been committed when it reads. It reads the hits and then their entries, so entries replaced between the two can give a hit another list of entries, or an empty one.
- **A database file that cannot be written**: exit 4, for `search` and `status` too, because each operation opens it for writing.
- **A `from` that is after the `to`**: no value passes, so only an entry with an empty value there, or without the field, does.
- **An item of `terms` that is blank, or the same as `text`**: it is a list like any other. A blank one is empty and changes nothing; a repeated one counts again in the fusion.
- **A table named `semantic_search_entries` that something else made, with other columns**: exit 4.

