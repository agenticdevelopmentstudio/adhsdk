
- **Data collected**: None by the store itself; it holds the text, titles and frontmatter its caller gives it.
- **Storage**: The three tables, in the caller's database file.
- **Transmission**: None. The store never opens a network connection.
- **Retention**: A record, its versions and its links are never removed: a record that is gone is tombstoned, and its content stays.
