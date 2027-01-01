
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes because the two files hold only the policy model and the stored settings, while mirroring, launch reopen, and presentation live in `WindowManager` and `GeneralSettingsPanelViewController`. `must-unit-test-business-logic` passes: `ReopenOnLaunchPolicyTests` covers all six `shouldReopen(systemDefault:)` combinations, every `displayName`, and the case count, and `WindowManagerRecentsTests` covers the explicit and Combine-driven mirroring of `recentWindowsCount`. `must-make-user-facing-strings-localizable` fails because `displayName` returns English literals shown to the user. `must-detect-corrupt-data` is partial because `recentWindowsCount` accepts any integer and passes it to AppKit unchecked outside the settings stepper's 0 to 50 range, and an undecodable stored policy silently falls back to `.useSystem`.

