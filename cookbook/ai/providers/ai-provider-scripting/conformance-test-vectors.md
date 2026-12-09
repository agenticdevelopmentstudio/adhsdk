
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| ai-provider-scripting-001 | one-per-configuration | `name of every AI provider` | The names Settings > AI Providers lists, in order. |
| ai-provider-scripting-002 | templates | `AI provider templates` | Every available template as `<plugin>/<template id>`. |
| ai-provider-scripting-003 | secret-refused | `value of provider field "apiKey" of AI provider 1`, a secret field | `NSOperationNotSupportedForKeyScriptError`, naming `apiKey`. |
| ai-provider-scripting-004 | model-checked | Set `model of AI provider 1` to "no-such-model" | `errAEEventFailed`, naming the provider's models; the model is unchanged. |
| ai-provider-scripting-005 | make-from-template, delete-clears | `make new AI provider with properties {template:T}`, then `delete` it | A provider named after T appears in Settings, then goes with its stored values. |
| ai-provider-scripting-006 | template-make-only | Set `template of AI provider 1` to another template | `NSOperationNotSupportedForKeyScriptError`. |
| ai-provider-scripting-007 | test-home-isolated | Under `APP_TEST_HOME`, make, edit and delete a provider | The scratch home's `AIProviders.json` changes; the app's real defaults domain and Keychain do not. |
