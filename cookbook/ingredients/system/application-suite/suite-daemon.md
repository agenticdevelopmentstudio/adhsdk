---
title: "Suite Daemon"
type: ingredient
language: en
license: MIT
summary: "A suite's optional daemon: a login item inside the host's bundle, registered with SMAppService.loginItem(identifier:), reached by every app over XPC by its Mach service name, run at login or while the suite's apps run, shown in a Daemon settings panel in a Shared card, and recovered or prompted for when it stops."
platforms:
  - swift
  - macos
tags:
  - application-suite
  - daemon
  - xpc
  - login-item
  - settings
depends-on:
  - 0c16ff3d-70a9-4de0-a42c-1b06ce77e6c3
  - d6e64a69-a937-4442-9c07-727bfdc083ca
  - 5f805ebc-14f2-4123-b78c-e74cca6b1445
related: []
references: []
approved-by: ""
approved-date: ""
id: e84cf32c-edb1-47da-9b49-658900e67f7a
version: 2.0.0
status: review
created: 2026-12-14
modified: 2026-12-19
author: Mike Fullerton
copyright: 2026 Mike Fullerton
---
A suite with an optional daemon: registered from inside the host, reached over XPC, with run modes, a settings panel and recovery.
## Overview
A suite may declare one daemon (`ApplicationSuiteDefinition.daemon`). It is an app bundle with no Dock icon inside the host, `<Host>.app/Contents/Library/LoginItems/<Name>.app`, registered by the host as a login item with `SMAppService.loginItem(identifier:)`, which writes nothing in `~/Library/LaunchAgents`. launchd gives a login item exactly one Mach service, named its bundle id, so the daemon's Mach service name is its bundle id; in a sandboxed suite that bundle id starts with the App Group id, which is what lets a sandboxed app look the service up.

Every app of the suite holds one XPC connection to the daemon (`ApplicationSuiteDaemonClient`), attaches to it at launch, and reads its state for the Daemon settings panel. The daemon admits only callers signed by the suite's team. It runs in one of two modes, a shared setting of the suite: at login (it stays up when every app has quit) or while apps run (it exits within 30 seconds of the last app's connection going, and the next app's call starts it again on demand).

A suite that declares no daemon has none of this: no panel, no registration, no connection.
## Behavioral Requirements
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
## Appearance
System › Daemon holds one Shared card with one group titled with the daemon's name:

- **Status**: the label `Status`, a coloured dot (green running, orange registered and not running or needs approval, grey not registered, red not found) and the state's text: `Running — pid <pid>, version <v>`, `Registered, not running`, `Needs your approval in Login Items`, `Not registered`, `Not found in the app bundle`.
- **Open Login Items Settings…**: a button, shown only when the state is needs approval.
- **Runs**: a popup with `At Login` and `While Apps Are Running`, showing the shared run mode.
- **Restart**: a button reading `Restart` while running, `Start` when registered and not running or not registered, disabled when approval is pending or the bundle lacks the daemon.
## States
| State | Status text | Button | Open Login Items Settings… |
|-------|-------------|--------|----------------------------|
| running | Running — pid <pid>, version <v> | Restart | hidden |
| registered, not running | Registered, not running | Start | hidden |
| needs approval | Needs your approval in Login Items | Restart, disabled | shown |
| not registered | Not registered | Start | hidden |
| not found in the bundle | Not found in the app bundle | Restart, disabled | hidden |
## Accessibility
Every control has an accessibility identifier and a label: `settings.daemon.status` (label `Status`, value the state's text), `settings.daemon.run-mode` (label `Runs`), `settings.daemon.restart` (label its title), `settings.daemon.open-login-items` (label its title).
## Conformance Test Vectors
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| sd-001 | state-mapping | bundle lacks the daemon, SMAppService `.enabled` | not found in the bundle, no register call |
| sd-002 | state-mapping | `.enabled`, daemon answers pid 42 | running, pid 42 |
| sd-003 | state-mapping | `.enabled`, no answer | registered and not running |
| sd-004 | state-mapping | `.requiresApproval` | needs approval |
| sd-005 | state-mapping | `.notFound`, bundle present | not registered |
| sd-006 | test-home-no-registration | `APP_TEST_HOME` set; launch, run mode change, Restart | zero register and unregister calls |
| sd-007 | not-running-error | call with nothing registered | `notRunning` error in under 5 s |
| sd-008 | while-apps-run | last attached connection goes, mode while-apps-run | exit after the idle delay (10 s) |
| sd-009 | at-login | last attached connection goes, mode at-login | no exit |
| sd-010 | prompt-approval | connection lost, `.requiresApproval` | one alert, no register |
| sd-011 | missing-no-loop | bundle lacks the daemon, connection lost repeatedly | one report, zero start attempts |
| sd-012 | no-daemon-nothing | definition without daemon | no panel, no status/register call, no connection |
| sd-013 | service-endpoints | listener publishes `adhd`; client asks for `adhd`, then `nope` | the endpoint; `serviceUnavailable`; attached count 0 |
| sd-014 | cli-probe | published `requiresApproval` with no answer / daemon answers (whatever was published, `requiresApproval` included) / published `enabled` with no answer / nothing published / no daemon declared | needs approval / running / registered not running / not registered / not found; no register call |
| sd-015 | test-home-no-connection | `APP_TEST_HOME`, opt-in off | no register, no connection made |
| sd-016 | test-home-no-connection | `APP_TEST_HOME`, opt-in on, nothing answers | connection attempted, no register, state not running |
| sd-017 | suite-default-run-mode | nothing stored, definition default `at-login` | controller reports `at-login` |
## Edge Cases

- A host bundle with no daemon in `Contents/Library/LoginItems/` reports *Not found in the app bundle* once, and nothing registers, connects, retries or prompts.
- SMAppService says `notFound` for a login item that is in the bundle but was never registered; with the bundle present that is *Not registered*, and the launch path registers it.
- A helper cannot ask SMAppService about the host's login item (only the bundle holding it can): it reads the status the host published in the suite's shared preferences, and asks the host to register by opening it quietly.
- launchd will not start a login item again within ten seconds of its last start (its minimum run time): a daemon killed just after it started comes back only after that, still inside the ten-second recovery limit when it had run for a while.
- Restart re-attaches only to a daemon whose pid differs from the old one, so it never reports the daemon it just stopped.
- A call to a name nobody vends, or to a daemon that never answers, fails within 4.5 seconds, not hangs.
- A caller not signed by the suite's team is refused by the listener: its call gets an error and no reply.
- A login item turned off in Login Items is prompted for once per state; the app starts nothing while it waits and reconnects once the user allows it.
- Under `APP_TEST_HOME` nothing registers or unregisters, unless a test opts in (`registersDaemonUnderTestHome`).
## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `definition.daemon` | suite member | none | The daemon; with none, the app has no daemon parts at all. |
| `application_suite.daemon_run_mode` | shared setting | the definition's `daemonDefaultRunMode` | `at-login` or `while-apps-run`. |
| `idleExitDelay` | seconds | 10 | How long the daemon waits, while apps run, after the last app goes. |
| `recoveryLimit` | seconds | 9 | How long an app keeps re-attaching after the daemon stopped. |
| `callTimeout` | seconds | 4.5 | The deadline of one XPC call. |
| `registersDaemonUnderTestHome` | bool | false | A test's opt-in to register under a scratch home. |
| `connectsToDaemonUnderTestHome` | bool | false | An app's opt-in to connect and attach (never register) under a scratch home. |
| `publish(service:endpoint:)` | listener call | none | Hands a named XPC service's endpoint to callers through the daemon's one Mach service. |
## Deep Linking

Not applicable: the daemon registers no URL.
## Localization

The status texts, the run mode titles, the button titles and the Login Items prompt are English only, as every settings title in the toolkit is.
## Accessibility Options

Not applicable: the status dot is never the only signal (the status text says the same), and the panel follows the theme's text roles.
## Feature Flags

Not applicable: the suite definition declaring a daemon is the switch.
## Analytics

Not applicable: nothing here emits analytics events.
## Privacy

- **Data collected**: None.
- **Storage**: The run mode and the published login item status, in the suite's shared preferences.
- **Transmission**: None; XPC stays on the machine, and only the suite's team-signed apps may call.
## Logging

Subsystem: the app's | Category: `ApplicationSuiteDaemonController`, `ApplicationSuiteDaemonListener`

| Event | Level | Message |
|-------|-------|---------|
| registered, attached, recovered | info | names the daemon, its pid and the run mode |
| missing bundle, refused register, connection lost | error / notice | names the daemon and the reason |
## Platform Notes

- **AppKit**: `macOS/Features/ApplicationSuite/`: `ApplicationSuiteDaemonController.swift` (launch path, run mode, recovery, prompt), `ApplicationSuiteDaemonClient.swift` (the XPC client with its deadline), `ApplicationSuiteDaemonListener.swift` (the daemon side: team requirement, attached apps, idle exit), `ApplicationSuiteDaemonXPC.swift`, `SMAppServiceDaemonRegistration.swift` and `ApplicationSuiteHelperDaemonRegistration.swift` (the two registrations), `ApplicationSuiteDaemonSettingsPanel.swift` (System › Daemon), `ApplicationSuiteLoginItemAlert.swift`, and the state, run mode, status, location and error types beside them. The sample suite's `SampleDaemon` and `SampleSandboxedDaemon` are the reference daemons.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonAlertPresenting.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonClient.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonConnecting.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonController.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonControlling.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonError.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonListener.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonLocation.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonRegistering.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonRunMode.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonState.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteDaemonXPC.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteHelperDaemonRegistration.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteLoginItemAlert.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteLoginItemStatus.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/ApplicationSuiteMachServiceConnector.swift` | confirmed (2.0.0) |
| macos | `packages/apple/AgenticDeveloperHubSDK/macOS/Features/ApplicationSuite/SMAppServiceDaemonRegistration.swift` | confirmed (2.0.0) |
| macos | `packages/apple/SampleSuite/Daemon/` | confirmed (2.0.0) |

## Design Decisions

**Decision**: The daemon is a login item (`SMAppService.loginItem(identifier:)`), never an agent or a launchd plist.
**Rationale**: The contract; the spike showed launchd gives a login item one Mach service, its bundle id, which the suite's apps (sandboxed too, when the id starts with the App Group) can reach.
**Approved**: pending

**Decision**: Both run modes register the login item; *While Apps Are Running* exits ten seconds after the last attached app and is started again on demand by the next app's Mach lookup. The default is *While Apps Are Running*.
**Rationale**: One registration path; the contract leaves the default open (recorded as an assumption).
**Approved**: pending

**Decision**: A sandboxed daemon's bundle id is the App Group id, a dot and its name lower-cased.
**Rationale**: A sandboxed app may only look up a Mach service whose name starts with its group.
**Approved**: pending
## Compliance

| Check | Status | Category |
|-------|--------|----------|
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.0 | 2026-12-19 | Mike Fullerton | How each run mode starts the daemon, and a change of mode taking effect live (application-suite 13.7) |
| 1.1.0 | 2026-12-15 | Mike Fullerton | Application suite phase 6: service endpoints by name, the suite's default run mode, no connection under a test home unless asked, prepareDaemon, the CLI probe |
| 1.0.0 | 2026-12-14 | Mike Fullerton | Initial creation |
