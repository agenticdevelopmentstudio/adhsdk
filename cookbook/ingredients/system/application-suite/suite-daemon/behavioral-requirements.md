**Bundle and registration**

- **daemon-location**: The daemon MUST be `<host bundle>/Contents/Library/LoginItems/<Name>.app`, `<Name>` its name in the definition; a helper finds it in its host (`<helper>/../../..`).
- **daemon-bundle-id**: The daemon's bundle id MUST be the host's id, a dot and its name lower-cased; in a sandboxed suite it MUST be the App Group id, a dot and its name lower-cased.
- **daemon-no-dock**: The daemon's Info.plist MUST declare no Dock icon (`LSUIElement` or `LSBackgroundOnly`).
- **register-login-item**: Registering MUST call `SMAppService.loginItem(identifier:)` with the daemon's bundle id, never `SMAppService.agent`, `mainApp` or a launchd plist, and MUST write no file in `~/Library/LaunchAgents`.
- **register-host-only**: Only the host registers or unregisters; a helper's registration status is the one the host last published to the shared preferences.
- **test-home-no-registration**: Under `APP_TEST_HOME` register and unregister MUST never be called, unless the app opts in for a live check.
- **test-home-no-connection**: Under `APP_TEST_HOME` an app MUST make no XPC connection to the daemon at all, its state left as read from the bundle and the login item, unless it opts in to connect (`connectsToDaemonUnderTestHome`); opted in, it attaches as it would outside a test home and still never registers. Opting in to register under a test home implies connecting.
- **one-controller-path**: An app that keeps its own delegate and joins through its membership MUST get its daemon controller from the same construction as one built on the suite's app delegate (`ApplicationSuiteDaemonControllerFactory`), with the same registration, test-home and default-run-mode rules, and its listed Daemon panel MUST show that controller.
- **prepare-before-start**: An app MUST be able to run its own step before the daemon's launch path starts (`prepareDaemon()`, awaited first), such as retiring an older copy of the daemon that holds a resource the new one needs; with no daemon declared it is never called.

**State**

- **five-states**: The reported state MUST be exactly one of: running (with pid and version), registered and not running, needs the user's approval, not registered, not found in the bundle.
- **state-mapping**: A bundle without the daemon MUST report not found whatever SMAppService says, and never register. Otherwise `.enabled` with a daemon that answers is running, `.enabled` with none registered and not running, `.requiresApproval` needs approval, `.notRegistered` and `.notFound` not registered.

**XPC**

- **mach-service-name**: Apps MUST connect with `NSXPCConnection(machServiceName:)` using the name from the definition, never a literal.
- **team-only**: The daemon's listener MUST set a code-signing requirement naming the suite's team id; a caller outside the team is refused and its call fails with no reply.
- **reconnect**: After the daemon restarts, the app's next call on the same client MUST succeed without the app relaunching.
- **not-running-error**: A call made while the daemon is not running MUST fail with an error saying it is not running, within 5 seconds.
- **service-endpoints**: A login item vends one Mach service, so the daemon MUST be able to publish other XPC services' listener endpoints by name (before or after it starts listening), and a caller MUST be able to fetch one by name over the suite's protocol; an unpublished name MUST fail with an error naming the daemon and the service. Fetching an endpoint MUST NOT count as an attached app, so a command-line tool can use it without keeping a while-apps-run daemon up.

**Run modes**

- **run-mode-shared**: The run mode MUST be a shared setting of the suite, `application_suite.daemon_run_mode`, `at-login` or `while-apps-run`; changing it in one app reaches the daemon and the other apps with no relaunch.
- **suite-default-run-mode**: With no run mode stored, the controller, the panel (with or without a controller) and the daemon's listener MUST use the suite definition's default run mode (`daemonDefaultRunMode`), itself `while-apps-run` unless the suite names another. A run mode an app sends the listener that names no mode MUST leave the daemon's mode as it is.
- **at-login**: At login, the daemon MUST be registered and MUST keep running when every app has quit.
- **while-apps-run**: While apps run, launching an app MUST start the daemon, and the daemon MUST exit within 30 seconds of the last attached app's connection going while no app is attached. The first app to start (the host or a helper) attaches over XPC, which starts the daemon through its Mach service with no registration call; the login item stays registered, so launchd still starts the daemon at login.
- **login-start-exits-at-once**: While apps run, a daemon that no caller connects to within its start window (2 seconds after it starts listening) MUST exit then, without waiting its idle delay; a connection within the window (an app's start on demand, whose queued XPC message arrives at once, or a tool fetching an endpoint) MUST leave the ordinary idle exit in charge. At login it MUST NOT exit early.
- **mode-change-live**: Changing the run mode MUST take effect in the running daemon in both directions with nothing reinstalled, unregistered or restarted.

**Recovery**

- **recover-killed**: When the connection is lost and the login item is still enabled, the app MUST start the daemon again and reconnect within 10 seconds, with no alert.
- **prompt-approval**: When the login item needs approval (turned off in System Settings), the app MUST show one alert naming the daemon, `Open Login Items Settings` (default) and `Not Now`, and MUST NOT try to start it; the same state does not alert again.
- **missing-no-loop**: When the daemon is not in the bundle, the app MUST report it in the log and the panel, show no alert and make no further start or register attempts.
- **no-daemon-nothing**: With no daemon declared there MUST be no Daemon panel, no registration call and no XPC connection.

**Command-line tools**

- **cli-probe**: A command-line tool MUST be able to read the daemon's state without an app or the main actor (`ApplicationSuiteDaemonProbe`): not found when the suite declares no daemon; running, with pid and version, when the daemon answers its status call, whatever the host published (only a running host refreshes that status, so it can still say `requiresApproval` after the user approved the login item with the host quit); otherwise needs approval when the host published `requiresApproval`, registered and not running when it published `enabled`, else not registered. It reads the status the host publishes in the suite's shared preferences (the App Group's defaults suite, or under `APP_TEST_HOME` the scratch data area's preferences file) and never registers or writes anything.
- **cli-enclosing-suite**: A command-line tool inside an app (`<App>.app/Contents/Helpers/<cli>`) MUST be able to read its suite's definition from the nearest enclosing app's Info.plist.
