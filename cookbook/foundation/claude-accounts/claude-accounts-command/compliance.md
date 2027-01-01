
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-keep-access-tokens-short-lived ([adc.guideline.implementing.security.token-handling](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/2598f495-1820-47e7-b7e7-ce548d390148)) | partial | Security |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` passes because parsing, presentation, terminal access, transport and the engine are separate types behind protocols, and the library names no daemon type. `must-unit-test-business-logic` is partial: the code and its tests exist, but the full suites had not been run over them when version 6.0.0 was written. The vectors from 065 on are held by the test classes named under them, and the earlier ones by the moved `ClaudeCommandTests`, `ClaudeCommandProgramNameTests`, `ClaudeCommandLibraryRulesTests`, `ClaudeInProcessTransportTests` and the usage tests under `Quota/`. `should-return-typed-errors` passes because every transport failure, vault failure and missing input has a defined message and exit code. `should-keep-access-tokens-short-lived` is partial: the library requests a 30-minute lifetime and never hands out the machine-wide login, but expiry and revocation are the engine's, not this library's. `must-make-user-facing-strings-localizable` fails because every user-facing string is English text in source with no localization table, as the Localization section states.

