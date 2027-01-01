
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-show-progress-past-200ms ([adc.guideline.implementing.ui.always-show-progress](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8d52028b-d358-4965-93a1-030fc8405068)) | partial | Performance |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |

`should-separate-ui-logic-and-data` passes because the plugin only translates between the tool protocol and plain text, leaving transport, provider and tool execution to others. `must-unit-test-business-logic` is partial: the suite covers pass-through, prompt building, history, a split block and a malformed block, but no test drives an unclosed tag, several calls, a native tool use, a decoder with no end, or the wrap-nothing failure. `should-return-typed-errors` passes: a plugin built with nothing wrapped fails every request with a described error, and a bad block is kept visible rather than dropped. `must-show-progress-past-200ms` is partial because the decoder emits nothing until the reply ends, leaving the caller to show a busy state. `should-validate-sanitize-escape-in-order` is partial: model output is parsed as JSON in a `try` and falls back to prose, but call names are not checked against the tools that were offered, so that check belongs to whatever executes the calls.

