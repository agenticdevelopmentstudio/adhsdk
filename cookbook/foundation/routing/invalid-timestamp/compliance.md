
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | partial | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the type only carries a message; deciding a timestamp is malformed and wording the message belong to `RouteRequest`. `must-unit-test-business-logic` is partial: `InvalidTimestampTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Routing/InvalidTimestampTests.swift`) covers vectors 001 to 006, and vectors 007 and 008 are covered by the `RouteRequest` tests; vectors 009 (a compile-failure check) and 010 (a source search) are skipped because a unit test cannot assert that code fails to compile or search the module source. `should-return-typed-errors` passes because the type exists to give a rejected timestamp a typed, equatable error instead of a bare string. `must-not-log-pii` is partial: the message echoes an untrusted query value and the type leaves escaping to its consumers, so each consumer MUST NOT log or render it unescaped (see Privacy).

