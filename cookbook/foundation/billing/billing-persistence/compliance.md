
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data passes: this is the seam that keeps rules in the shared tier and storage in the host. must-unit-test-business-logic is partial: `BillingPersistenceConformanceTests` names all nine vectors and skips each one, because the guard, transaction and cursor semantics belong to the host's SQLite store (`DatabaseManager`), which is outside this repository, and a fake would only assert its own code. It tests the value types the contract defines (session row, segment context, stored entry, overwrite guards).

