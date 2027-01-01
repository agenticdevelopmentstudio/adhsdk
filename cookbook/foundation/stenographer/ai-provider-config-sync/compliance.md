
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |

`should-separate-ui-logic-and-data` passes because the types only describe the wire shape; applying it, persisting it and recording what landed are done elsewhere. `must-unit-test-business-logic` is partial because `AIProviderConfigSyncConformanceTests` (`AgenticDeveloperHubSDKCoreTests/Stenographer/AIProviderConfigSyncConformanceTests.swift`) tests vectors 001 to 009; vector 010 (the alias) is skipped there and covered by `AIPluginKitTests`, vector 011 is compile-time and skipped, and vectors 006 and 007 test only the wire shape there while the daemon's full versus partial semantics are covered by `PreferencesServiceTests`. `must-require-tls-1-2-minimum` is partial because the body carries secrets in clear text over loopback HTTP or XPC, with no encryption or redaction in the types; the transport's protections belong to the sender and daemon.

