
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | privacy-and-data |

The declaration holds only a key, a type and a default, and leaves storage to the settings store, matching to `GitIgnoreMatcher`, and display to the macOS view controllers (should-separate-ui-logic-and-data: passed). `UserSettingsFileBrowserTests` (`Tests/AgenticDeveloperHubSDKCoreTests/SettingStorage/UserSettingsFileBrowserTests.swift`) asserts every vector: the key name, default, secure flag, store round trips and shared declaration, and the matcher semantics through `GitIgnoreMatcher` (must-unit-test-business-logic: passed). The setting stores only what the user types, with an empty default (should-collect-only-what-is-needed: passed).

