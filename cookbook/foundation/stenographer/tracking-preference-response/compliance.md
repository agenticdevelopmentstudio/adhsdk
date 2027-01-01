
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

should-separate-ui-logic-and-data passes: the struct holds three immutable values and an init; hook installation, marker reading and the HTTP mapping live in `PreferencesService`, `ClaudeHookInstaller` and `PreferenceRoutes`. must-unit-test-business-logic passes: vectors 001 to 006 are asserted through `PreferencesServiceTests`, 007 and 010 are added there (`testV007_…`, `testV010_…`), and 008, 009 and 011 are in `TrackingResponseConformanceTests` (`TrackingPreferenceResponseConformanceTests.swift`). should-collect-only-what-is-needed passes: the reply holds two Bools and one status word and no session data.

