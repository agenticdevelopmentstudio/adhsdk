
- **The database's directory does not exist**: exit 4; the command makes no directory.
- **The file is not a SQLite database**: exit 4.
- **A model path that does not exist**: status-model-failure for `status`, index-model-failure for `index`.
- **A run at a terminal**: `status` does not wait for input (status-ignores-stdin).
- **A `content` that is an empty string**: it is text, not an omitted one. A document whose text is blank is held with no passage, and is unchanged when the next run gives the same text.
- **Two field names in one entry that differ only in Unicode normalization** (one precomposed, one decomposed): the JSON reader takes them for one key, and one of the two values is lost.
- **Two runs of `index` on one database at once**: they are not kept apart. Each commits what it has, and one may exit 4. The next run that has the database to itself brings it in line with its own input.
- **A table named `semantic_search_entries` that something else made, with other columns**: exit 4.

