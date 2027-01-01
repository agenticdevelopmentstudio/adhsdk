
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because the file only decodes lines and encodes the input line; spawning claude, reading its pipes and acting on messages belong to the process and session types. `must-unit-test-business-logic` passes: every vector, 001 to 021, has a test in `AgenticDeveloperHubSDKCoreTests/Partner/ClaudeStreamJSONTests.swift`, covering assistant text and tool use, error results, the lost-session cases, unknown types, non-JSON input, system init, the input line shape, thinking blocks, `tool_result` content, string message content, the top-level-array error, the dropped non-string errors and unescaped slashes. `should-return-typed-errors` passes because a bad line raises a typed `DecodingError` with a stated reason. `must-degrade-gracefully` passes because unknown message types, block types and field shapes decode to `.other` or absent values rather than failing.

