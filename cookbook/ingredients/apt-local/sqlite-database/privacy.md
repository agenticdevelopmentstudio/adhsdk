
- **Data collected**: None.
- **Storage**: The ledger table holds a namespace name, a migration number and a time per applied migration, in the caller's database file. The marks table, which the helper creates the first time it applies a migration in the file and keeps (a file migrated by an earlier version of the helper holds it only once this helper has applied a migration there), holds a random value per migration being applied, and can keep one afterwards, for example after a cleanup that failed, after a process ended before its cleanup ran, or from a migration that breaks migration-must-not-commit; such a mark is never counted.
- **Transmission**: None.
- **Retention**: Ledger rows are never removed, nor is the marks table; a successful attempt deletes its own mark, and a mark left behind (see Storage) stays.
