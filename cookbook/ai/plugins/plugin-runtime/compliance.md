
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Notes: should-separate-ui-logic-and-data passes because the component splits into three
independent responsibilities — plugin lifecycle (`AIPluginsCoordinator`),
configuration modeling and persistence (`AIProviderConfigStore`,
`AIProviderResolver`, `AIProviderDefaults`, `AIProviderMigration`,
`PluginConfigStore`), and conversation driving (the two
`ChatConfigProvider` + chat-engine pairs) — and none reaches into
another's storage. must-unit-test-business-logic passes because the conformance vectors trace to
`LocalChatSessionTests`, `AIProviderConfigStoreTests`,
`AIProviderResolverTests`, `AIProviderMigrationTests`, and
`AIProviderDefaultsTests`, which exercise streaming, seeding, resolution,
migration, and first-run defaults without a live provider. must-use-platform-secure-storage
passes because every `.secret` field is persisted through a
`UserSetting<String>` constructed with `isSecure: true`, so credentials land
in the Keychain and never in plain user defaults (see Privacy).
should-validate-sanitize-escape-in-order and should-return-typed-errors are partial because
`MCPChatToolSource.callTool` decodes the model's `argumentsJSON` with `try?`
and forwards `nil` arguments on a decode failure instead of reporting a tool
error — see mcp-tool-source-argument-validation and its Design Decision — while
the other failure paths (no configured provider, unknown tool, a throwing
MCP call) surface as explicit `ChatError` or tool-error text.
must-make-user-facing-strings-localizable fails because the user-facing error strings listed
under Localization are English literals with no localization mechanism.
