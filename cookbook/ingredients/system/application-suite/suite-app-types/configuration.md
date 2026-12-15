
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition` | suite definition | required | The suite. |
| `name` | string | required | The app's name in the definition. |
| `settingsPanels` | hook | none | The app's own settings panels, filed under the heading each names (the app's name when none), after the listed ones. |
| `didLaunch` | hook | none | Called once the suite's parts are in place. |
| `daemonRegistration`, `daemonConnector`, `daemonAlertPresenter` | injected | the system's | How the daemon is registered, reached and prompted for (`system/application-suite/suite-daemon`); a test injects its own. |
| `registersDaemonUnderTestHome` | bool | false | Lets a test register the daemon under a scratch home. |
