**Bundle and registration**

- **daemon-location**: The daemon MUST be `<host bundle>/Contents/Library/LoginItems/<Name>.app`, `<Name>` its name in the definition; a helper finds it in its host (`<helper>/../../..`).
- **daemon-bundle-id**: The daemon's bundle id MUST be the host's id, a dot and its name lower-cased; in a sandboxed suite it MUST be the App Group id, a dot and its name lower-cased.
- **daemon-no-dock**: The daemon's Info.plist MUST declare no Dock icon (`LSUIElement` or `LSBackgroundOnly`).
- **register-login-item**: Registering MUST call `SMAppService.loginItem(identifier:)` with the daemon's bundle id, never `SMAppService.agent`, `mainApp` or a launchd plist, and MUST write no file in `~/Library/LaunchAgents`.
- **register-host-only**: Only the host registers or unregisters; a helper's registration status is the one the host last published to the shared preferences.
- **test-home-no-registration**: Under `APP_TEST_HOME` register and unregister MUST never be called, unless the app opts in for a live check.

**State**

- **five-states**: The reported state MUST be exactly one of: running (with pid and version), registered and not running, needs the user's approval, not registered, not found in the bundle.
- **state-mapping**: A bundle without the daemon MUST report not found whatever SMAppService says, and never register. Otherwise `.enabled` with a daemon that answers is running, `.enabled` with none registered and not running, `.requiresApproval` needs approval, `.notRegistered` and `.notFound` not registered.

**XPC**

- **mach-service-name**: Apps MUST connect with `NSXPCConnection(machServiceName:)` using the name from the definition, never a literal.
- **team-only**: The daemon's listener MUST set a code-signing requirement naming the suite's team id; a caller outside the team is refused and its call fails with no reply.
- **reconnect**: After the daemon restarts, the app's next call on the same client MUST succeed without the app relaunching.
- **not-running-error**: A call made while the daemon is not running MUST fail with an error saying it is not running, within 5 seconds.

**Run modes**

- **run-mode-shared**: The run mode MUST be a shared setting of the suite, `application_suite.daemon_run_mode`, `at-login` or `while-apps-run`; changing it in one app reaches the daemon and the other apps with no relaunch.
- **at-login**: At login, the daemon MUST be registered and MUST keep running when every app has quit.
- **while-apps-run**: While apps run, launching an app MUST start the daemon, and the daemon MUST exit within 30 seconds of the last attached app's connection going while no app is attached.

**Recovery**

- **recover-killed**: When the connection is lost and the login item is still enabled, the app MUST start the daemon again and reconnect within 10 seconds, with no alert.
- **prompt-approval**: When the login item needs approval (turned off in System Settings), the app MUST show one alert naming the daemon, `Open Login Items Settings` (default) and `Not Now`, and MUST NOT try to start it; the same state does not alert again.
- **missing-no-loop**: When the daemon is not in the bundle, the app MUST report it in the log and the panel, show no alert and make no further start or register attempts.
- **no-daemon-nothing**: With no daemon declared there MUST be no Daemon panel, no registration call and no XPC connection.
