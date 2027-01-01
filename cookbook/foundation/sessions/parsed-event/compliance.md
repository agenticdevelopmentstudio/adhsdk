
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data passes: the type only stores one event's fields, while parsing is `ParseResult`, encoding is the envelope extension and persistence is the spool and ingest store. must-unit-test-business-logic is partial: `Tests/AgenticDeveloperHubSDKCoreTests/Sessions/ParsedEventConformanceTests.swift` covers parsed-event-001 to 009; parsed-event-010 is skipped because it is a static check (every stored property is `let`), not a runtime test.

