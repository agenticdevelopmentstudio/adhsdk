
- **Python**: three modules. `apt_local/records.py` holds the functions and the store's migration list, `apt_local/records_schema.py` the statements that create the three tables and the two indexes, and `apt_local/legacy_records.py` the adopting of the earlier tables. They use `sqlite3`, `hashlib`, `json`, `uuid` and `typing` from the standard library and the package's own `migrations` and `clock`. Written for Python 3.9. The connection is one from `open_database`, whose rows are `sqlite3.Row`: the store reads columns by name. The `sqlite3` module opens a transaction by itself before an `INSERT` or an `UPDATE`, which is the transaction a write leaves open for the caller.
- **Backend**: the tables are aligned with `content.markdown` and `content.markdown_versions` of the hub backend's Postgres schema. The types differ where SQLite's do: `frontmatter` is JSON text where the backend's is `jsonb`, and a time is an ISO-8601 string where the backend's is a timestamp. Converting them is the sync work's.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->
