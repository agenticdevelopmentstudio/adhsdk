
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

Assessed against `packages/local/src/apt_local/`. Separation of concerns passes: `database.py` opens a file, `migrations.py` keeps the ledger and applies migrations, and `clock.py` gives the time, each with no other concern. Unit-test coverage passes: `test_database.py`, `test_migrations.py` and `test_clock.py` hold each requirement with `unittest` and pass under Python 3.9 and 3.13. Explicit error handling passes: the error classes the helper defines are `MigrationError` and its subclasses (`MigrationListError`, `SchemaTooNewError`, `MigrationTransactionError`), what the helper does and what reaches the caller when a migration or the helper's own work on its transaction fails are as failure-rolls-back and migration-must-not-commit say, and a path that holds no database fails as not-a-database says.
