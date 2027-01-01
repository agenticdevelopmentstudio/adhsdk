
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | partial | Privacy and Data |

`should-separate-ui-logic-and-data` passes because `AIChatContext.swift` performs no
I/O, storage, or transport of its own — per its own doc comments, the host
resolves and injects configuration, `AIPlugin.buildRequest(_:)` translates
the context into a request, and this file is only the data shape shared
between them. `should-collect-only-what-is-needed` is `partial`: `AIPluginConfig.values`
carries the plugin's *entire* resolved field set — including a credential,
when the template declares one — as a single undifferentiated dictionary
passed into `AIChatContext`, with no narrower, credential-free view
available to a caller that only needs `model` or `baseURL`, and no
redaction safeguard on the type's default description (see the Privacy
section).

`must-unit-test-business-logic` is partial: no test file targets `AIChatContext.swift` itself, but the type is constructed as the input of `PluginRequestTests.swift` (request building for each provider plugin) and `PluginTransportTests.swift` / `PluginTransportFramingTests.swift`, so its field shape is exercised indirectly while its defaults and equality are never asserted on their own.

