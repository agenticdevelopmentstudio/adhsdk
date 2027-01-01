
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

The contract separates concerns cleanly: the protocol and value types hold no UI, storage or network code, and platform specifics reach it only through the type-erased anchor. `AccountsTests.swift` now covers `AccountUser.initials`, the weak anchor, `AccountState` equality, construction without validation, and the hidden Signup row for a conformer with no signup URL (AC-001 to AC-008, AC-011 to AC-013). Coverage is partial: AC-009 (`onChange` single slot) and AC-010 (`restore()` idempotence) are protocol contracts with no implementation in this source, only stub conformers, so they are skipped. The source makes no log calls, so personal data in `AccountUser` is not written to logs here.

