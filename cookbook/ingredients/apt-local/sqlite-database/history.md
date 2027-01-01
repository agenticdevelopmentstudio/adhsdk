
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-12-31 | Mike Fullerton | failure-rolls-back, migration-must-not-commit, no-open-transaction, ledger, caller-clock and clock-returns-text are rewritten: what the helper rolls back and records, and what reaches the caller, when a migration or the helper's own work on its transaction fails are as failure-rolls-back and migration-must-not-commit say; the helper does not try to tell whether a migration committed (see the design decision); the statements the helper runs are listed for a caller's authorizer |
| 1.0.1 | 2026-12-31 | Mike Fullerton | Compliance assessed against the code |
| 1.0.0 | 2026-12-30 | Mike Fullerton | Initial creation |
