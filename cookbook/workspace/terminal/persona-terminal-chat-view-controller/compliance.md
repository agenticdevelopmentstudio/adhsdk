
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

The session, plugin loading, provider resolution and chat drawing sit in other
types, but this one controller also holds the settings storage, the status
rules, the model-list fetch and the options-sheet construction, so
should-separate-ui-logic-and-data is partial. `PersonaTerminalChatToolsTests` covers the
tool wiring and the tool caller only; no test covers the status rules, the
settings round trips, the model list or teardown, so coverage is partial. A
failed live fetch falls back to the template list, but a plugin that fails to
load is logged nowhere and surfaces only as the session's generic
`No AI provider is configured.` turn failure (`plugin-load-failure-silent`),
so error handling is partial. The controls carry accessibility identifiers but
not labels (the open question on `control-labels`), so screen-reader support is
partial. Every user-facing string is an English literal, so must-make-user-facing-strings-localizable
fails.

