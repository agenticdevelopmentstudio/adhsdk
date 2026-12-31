
- **Data collected**: None.
- **Storage**: The ledger table holds a namespace name, a migration number and a time per applied migration, in the caller's database file. The marks table holds a random value per migration being applied, and keeps one only when the cleanup after a failed migration failed too.
- **Transmission**: None.
- **Retention**: Ledger rows are never removed.
