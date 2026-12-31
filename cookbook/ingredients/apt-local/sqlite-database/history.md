
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-31 | Mike Fullerton | A migration that ends the helper's transaction is a MigrationTransactionError when its attempt's mark proves it committed there, or when it returns and the helper's release of its savepoint then fails; one that raises with its mark absent reaches the caller as its own exception; one that commits, opens a savepoint of the same name again and returns is not detected, and what follows is not defined by the helper (see the design decision on a release that fails); whatever fails once the helper has begun a migration's transaction, no transaction is left open unless a rollback itself fails, which the error says; a call made with a transaction already open is refused and that transaction left as it was |
| 1.0.1 | 2026-12-31 | Mike Fullerton | Compliance assessed against the code |
| 1.0.0 | 2026-12-30 | Mike Fullerton | Initial creation |
