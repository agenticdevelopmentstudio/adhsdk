
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-use-consistent-rest ([adc.guideline.implementing.networking.api-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49399746-a81f-4163-8b07-0cfa11d87c2e)) | passed | Access Patterns |

`should-separate-ui-logic-and-data` passes because the table only orders and dispatches handlers; the HTTP transport, the handlers' business logic and what to do with an unclaimed request belong to the daemon and its routes. `must-unit-test-business-logic` passes: every vector (001 to 013) has a test in `RouteTableTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Routing/RouteTableTests.swift`). `should-use-consistent-rest` passes because dispatch is one deterministic rule, ordered first-claim-wins, over a transport-free request.

