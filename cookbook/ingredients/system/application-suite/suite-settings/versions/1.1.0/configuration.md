
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | none (required) | The suite. |
| `appName` | string | none (required) | The app whose per-app folder holds its own settings. |
| `environment` | [string: string] | the process environment | Read for `APP_TEST_HOME`. |
| `sharedKeys` | shared-settings key set | the suite's set | Which keys are shared. |
| `realSharedDefaults` | defaults suite | `UserDefaults(suiteName: <group id>)` | The real group suite; never read under a scratch home. |
