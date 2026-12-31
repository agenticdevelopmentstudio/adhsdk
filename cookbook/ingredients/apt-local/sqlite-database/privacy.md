
- **Data collected**: None.
- **Storage**: The ledger table holds a namespace name, a migration number and a time per applied migration, in the caller's database file. The marks table holds a random value per migration being applied, and keeps one only when a cleanup failed, or when the process ended after a migration's commit and before its cleanup ran; such a mark is never counted.
- **Transmission**: None.
- **Retention**: Ledger rows are never removed.
