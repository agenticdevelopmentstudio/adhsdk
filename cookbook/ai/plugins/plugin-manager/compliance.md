
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy And Data |

should-return-typed-errors is `partial`: loading a plugin (individually or via "load all") reports every failure as a typed error, but discovery's directory-enumeration failure is swallowed with no log and no thrown error (see `search-path-enumeration-failure` and its Design Decision). should-fail-gracefully-in-production-loudly-in-debug passes because "load all plugins" isolates each plugin's failure into its failures list and keeps loading the rest. must-make-user-facing-strings-localizable fails because every error message is an unlocalized English literal (see Localization). must-not-log-pii passes because every logged value is a plugin identifier, display name, schema number, or bundle filename — never a credential or user-content value.

`should-separate-ui-logic-and-data` passes because `AIPluginManager` only discovers plugin bundles, caches descriptors and loaded plugin instances, and reports load failures; descriptor decoding lives in `AIPluginDescriptor` and driving a plugin's request lives in the transport. `must-unit-test-business-logic` is partial: `AIPluginManagerTests.swift` covers empty and missing directories, a valid bundle, incompatible schema and missing descriptor skips, unknown identifiers, unloading, and `loadAllPlugins` failure isolation, but nothing exercises an unenumerable search-path entry or an empty app name.

