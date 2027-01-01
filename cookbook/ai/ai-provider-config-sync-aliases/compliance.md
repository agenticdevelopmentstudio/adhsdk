
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because the file only maps names: the shape lives in Core, and sending and applying live elsewhere. `must-unit-test-business-logic` is partial because `AIProviderConfigSyncTests` (`testRoundTrip`, `testDecodesMissingSelectionAsNil`) exercises the aliases through the plugin layer, but no test in the plugin layer's test target covers the optional `removedConfigIds` field (only the Core and Database test targets do) or asserts that the alias and the Core type are one type.

