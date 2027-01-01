
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |

should-separate-ui-logic-and-data passes: the extension only serializes one event and names the session, while parsing, spooling and quarantining are other types. must-unit-test-business-logic passes: `ParsedEventEnvelopeConformanceTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Sessions/ParsedEventEnvelopeConformanceTests.swift`) has one test per vector 001-016, covering the key set, the omitted-key rules, the round trip and `notSerializable`. should-return-typed-errors passes: an unserializable payload throws a typed error before any bytes exist and other encoder errors propagate. no-hardcoded-strings is not applicable: the error description is developer-facing log text (see Design Decisions), so the check is omitted.

