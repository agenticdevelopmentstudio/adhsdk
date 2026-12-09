
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `AIProviderConfigStore.backing` | provider backing | the user-settings backing | Where the configurations and their values are kept; the registry backing when the host installs it. |
| `AIProviderStorage` | `.appSettings` or `.file(URL)` | `.forLaunch()`: `.appSettings`, or `.file(<APP_TEST_HOME>/Library/Application Support/<Name>/AIProviders.json)` under a scratch home | Passed to the AI plugins coordinator when the app composes it; `.file` installs `FileAIProviderConfigBacking`, which keeps everything, secrets included, in that one file. |
