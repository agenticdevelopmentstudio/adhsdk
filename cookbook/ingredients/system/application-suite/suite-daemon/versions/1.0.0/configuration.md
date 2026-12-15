
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition.daemon` | suite member | none | The daemon; with none, the app has no daemon parts at all. |
| `application_suite.daemon_run_mode` | shared setting | `while-apps-run` | `at-login` or `while-apps-run`. |
| `idleExitDelay` | seconds | 10 | How long the daemon waits, while apps run, after the last app goes. |
| `recoveryLimit` | seconds | 9 | How long an app keeps re-attaching after the daemon stopped. |
| `callTimeout` | seconds | 4.5 | The deadline of one XPC call. |
| `registersDaemonUnderTestHome` | bool | false | A test's opt-in to register under a scratch home. |
