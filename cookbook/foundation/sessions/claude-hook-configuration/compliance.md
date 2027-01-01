
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data passes: this type only carries values and derives paths, while reading and editing `settings.json` is `ClaudeHookInstaller`'s job, status-line files are `ClaudeStatusLine`'s and drop writing is `HookDropWriter`'s. must-unit-test-business-logic is partial: `ClaudeHookConfigurationConformanceTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Sessions/ClaudeHookConfigurationConformanceTests.swift`) tests 20 of 22 vectors, and the installer tests cover the rest of the helper path and marker files. Vectors 017 (the default executable traps, which would crash the runner) and 018 (the home directory cannot be changed inside a test process) are skipped.

