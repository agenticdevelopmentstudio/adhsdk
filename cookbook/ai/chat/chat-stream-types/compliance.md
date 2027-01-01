
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because all three files perform no I/O,
storage, or transport of their own — per `no-persistence-no-side-effects`
above, they are only the data shapes shared between a chat backend, a tool
source, and the chat UI, each of which owns its own logic elsewhere.
`should-return-typed-errors` passes because `ToolResult` represents a failed
tool call as an explicit `isError: Bool` field on returned data rather than
throwing, swallowing, or logging the failure silently — the same
explicit-outcome shape `ChatToolSource.callTool`'s return tuple already
uses.

`must-unit-test-business-logic` is partial. `ChatStreamTypesConformanceTests.swift` (Core tests) and `ChatStreamTypesLocalSessionConformanceTests.swift` (macOS tests) cover chat-tool-types-001 to 008, 010 to 013, 015 and 017. Vectors 009 and 014 (field immutability) are skipped because they are compile-time properties of `let` fields that cannot be observed at runtime, and 016 (no I/O references) is skipped because it is a source-inspection property.

