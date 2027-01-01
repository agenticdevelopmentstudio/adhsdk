
| Check | Status | Category |
|-------|--------|----------|
| [adc.check.best-practices.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5ff14706-ab76-5c69-8a69-109919512b76) | passed | best-practices |
| [adc.check.best-practices.unit-test-coverage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8c0c971b-350f-55ee-90ef-78b3863de437) | passed | best-practices |
| [adc.check.best-practices.explicit-error-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0813f93d-65e6-5559-8d81-422b37af430a) | passed | best-practices |

Assessed against `records.py`, `records_schema.py` and `legacy_records.py` in `packages/local/src/apt_local/`. Separation of concerns passes: the functions, the statements that create the tables, and the adopting of the earlier tables are three modules, and the store reads no table but its own three. Unit-test coverage passes: the `test_records_*.py` and `test_legacy_records_*.py` suites hold each requirement and edge case with `unittest`, on a new database and on a fixture in narratives' shape, with foreign-key enforcement on and off, and pass under Python 3.9 and 3.13. Explicit error handling passes: what adopting cannot carry over whole is refused with `RecordTablesError`, naming what it found, before anything changes; content that cannot be encoded as UTF-8 raises `UnicodeEncodeError` before a write; and every other failure is SQLite's own error, raised inside the caller's transaction, which the caller ends, or inside the migration's, which the helper rolls back.
