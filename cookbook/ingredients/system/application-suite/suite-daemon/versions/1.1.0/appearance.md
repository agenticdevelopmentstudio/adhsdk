System › Daemon holds one Shared card with one group titled with the daemon's name:

- **Status**: the label `Status`, a coloured dot (green running, orange registered and not running or needs approval, grey not registered, red not found) and the state's text: `Running — pid <pid>, version <v>`, `Registered, not running`, `Needs your approval in Login Items`, `Not registered`, `Not found in the app bundle`.
- **Open Login Items Settings…**: a button, shown only when the state is needs approval.
- **Runs**: a popup with `At Login` and `While Apps Are Running`, showing the shared run mode.
- **Restart**: a button reading `Restart` while running, `Start` when registered and not running or not registered, disabled when approval is pending or the bundle lacks the daemon.
