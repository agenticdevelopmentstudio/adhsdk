
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-31 | Mike Fullerton | A migration that raises reaches the caller as its own exception, whatever it did first; one that returns and whose savepoint the helper then cannot release is a MigrationTransactionError that says only that the release failed, that this attempt recorded nothing and that anything already committed is not undone; the helper does not try to tell whether a migration committed; one that commits, opens a savepoint of the same name again and returns is not detected, and what follows is undefined (see the design decision on a release that fails); whatever fails once the helper has begun a migration's transaction, no transaction is left open unless a rollback itself fails, which the error says; a call made with a transaction already open is refused and that transaction left as it was; the statements the helper runs are listed for a caller's authorizer |
| 1.0.1 | 2026-12-31 | Mike Fullerton | Compliance assessed against the code |
| 1.0.0 | 2026-12-30 | Mike Fullerton | Initial creation |
