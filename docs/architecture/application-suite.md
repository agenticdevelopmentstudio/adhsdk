# Building an application suite

An application suite is a host app that carries helper apps and, optionally,
a daemon, all sharing one data area, one set of shared preferences and one
settings layout. The feature is `macOS/Features/ApplicationSuite/` in
AgenticDeveloperHubSDKMacOS. This page is the order to put a suite together
in; each part's exact behaviour is its recipe, under
`cookbook/ingredients/system/application-suite/`:

| Part | Recipe |
|---|---|
| The definition and the bundle id scheme | `suite-definition.md` |
| The data area | `suite-data-area.md` |
| Shared and per-app settings | `suite-settings.md` |
| The settings window's layout and Shared cards | `suite-settings-layout.md` |
| The host and helper app types | `suite-app-types.md` |
| Finding, launching and quitting helpers | `suite-helper-launching.md` |
| The host's Applications menu | `suite-applications-menu.md` |
| The global menu bar menu, Dock and menu bar switches, icon chooser | `suite-global-menu.md` |
| The optional daemon | `suite-daemon.md` |

Which permissions one grant covers across the suite is measured in
[application-suite-permission-sharing.md](application-suite-permission-sharing.md).
The working example is `packages/apple/SampleSuite/`: a host, two helpers and
a daemon, built once unsandboxed and once sandboxed, with tests that launch
the built apps under a scratch `APP_TEST_HOME`. Every name below in angle
brackets is your suite's own; nothing here requires a name from another suite.

## 1. Declare the suite

A suite is one `ApplicationSuiteDefinition`:

```swift
ApplicationSuiteDefinition.scheme(
    id: "<host bundle id>",            // the suite's id is the host's bundle id
    hostName: "<Host>",
    helperNames: ["<HelperA>", "<HelperB>"],   // the suite's order
    daemonName: "<daemon>",            // or nil: no daemon
    appGroupID: "<TEAMID>.<group>",    // team-prefixed on macOS
    isSandboxed: true,                 // or false
    daemonDefaultRunMode: .whileAppsRun,       // or .atLogin
    retiredIdentities: [])             // ids the apps shipped under before, newest first
```

**The bundle id scheme.** The host's bundle id is the suite's id. Each
helper's is the host's id, a dot, and the helper's name lower-cased in full
(`<HelperA>` → `<host bundle id>.<helpera>`). The daemon's is the same, except
in a sandboxed suite, where it is the App Group id, a dot and its name
lower-cased: launchd names a login item's Mach service after its bundle id, and
a sandboxed app may look up only a Mach service that starts with its group.
`validate()` throws naming every member whose id breaks the scheme;
`scheme(...)` builds members that follow it.

**Spell it once, in the project file, and read it from Info.plist.** Put the
names and ids in build settings, and have every app's Info.plist (the host's,
each helper's and the daemon's) carry them under these keys, which
`ApplicationSuiteDefinition(infoDictionary:)` reads (`ApplicationSuiteDefinition.InfoKey`):

| Info.plist key | Value |
|---|---|
| `ApplicationSuiteIdentifier` | the suite's id (the host's bundle id) |
| `ApplicationSuiteHostName` | the host's name |
| `ApplicationSuiteHelperNames` | the helpers' names, comma-separated, in order |
| `ApplicationSuiteAppGroupIdentifier` | the App Group id, team prefix included |
| `ApplicationSuiteDaemonName` | the daemon's name; absent or empty: no daemon |
| `ApplicationSuiteDaemonRunMode` | `at-login` or `while-apps-run`; absent: `while-apps-run` |
| `ApplicationSuiteRetiredIdentifiers` | `<App>=<old bundle id>,…`, newest first; absent: none |
| `ApplicationSuiteSandboxed` | `YES` (or `true`, `1`, a Boolean) for a sandboxed suite, whose daemon id and Mach service are `<App Group id>.<name lower-cased>`; absent or anything else: not sandboxed |

An Info.plist without the id, the host name or the App Group reads as no
suite. In an app, `ApplicationSuiteDefinition.mainBundle` is the running
bundle's suite; in a command-line tool inside an app
(`<App>.app/Contents/Helpers/<cli>`), `ApplicationSuiteDefinition.enclosingApp(of:)`
reads the nearest enclosing `.app`'s. (The sample builds its definition in
Swift, `Shared/SampleSuiteDefinition.swift`, to switch its daemon on and off
per test run; a shipping suite reads Info.plist so the ids are never spelled
twice.)

**The App Group.** Every app and the daemon carry
`com.apple.security.application-groups` with the group id. A team-prefixed
group needs no provisioning profile on macOS. A secure shared setting (an AI
provider key, the hub session) goes to the Keychain access group
`com.agenticdevelopmentstudio.shared` (`sharedKeychainGroup`), so each app that
reads one also carries `keychain-access-groups` with
`$(AppIdentifierPrefix)com.agenticdevelopmentstudio.shared`, which a
Developer ID signature honours only with a provisioning profile per bundle id.

**What the definition gives you.** The data area,
`~/Library/Group Containers/<group id>/` (`ApplicationSuiteDataArea`), with
each app's folder `<App>/` and database `<App>/<App>.db`; any bundle whose
Info.plist names the group keeps every folder of its own there, never in
`Application Support` (`AppStorageLocation`). The shared preferences, the
group's defaults suite (`ApplicationSuiteSharedPreferences`), for the keys in
`SharedSettingKeys.applicationSuite`; every other setting is per app, in
`<App>/Preferences.plist`. Under `APP_TEST_HOME=H` all of it moves under
`H/Library/Group Containers/<group id>/`, secure settings are kept in memory,
and nothing real is touched: installing the suite's settings
(`ApplicationSuiteSettings.install(into:)`) also moves the flags kept outside
them, the permission records and the custom file-type list, to memory, so
nothing goes to the owner's `UserDefaults.standard`.

## 2. The host

The host is an app target whose `main.swift` builds the host type:

```swift
import AgenticDeveloperHubSDKMacOS

guard let definition = ApplicationSuiteDefinition.mainBundle else { exit(1) }
ApplicationSuiteHostAppDelegate(definition: definition, globalMenu: <global menu or nil>).run()
```

`ApplicationSuiteHostAppDelegate` (over `ApplicationSuiteAppDelegate`) opens
the host's suite settings and database, installs the standard main menu with
the Applications menu, builds the settings window in the suite's layout,
hands the app its helper launcher (`launcher`), and, when the suite has a
daemon, registers and starts it. Subclass it to add the host's own parts:
override `mainMenuConfiguration()`, `makeGeneralPanel()` or `prepareDaemon()`
(run before the daemon's launch path, for retiring an older copy of the
daemon), and set `additionalSettingsPanels`, `didLaunch` or
`willMakeSettingsWindow`.

**The global menu bar menu** is optional. Pass an
`ApplicationSuiteGlobalMenu(icons: [ApplicationSuiteMenuBarIcon(id:name:image:isTemplate:)], hostItems: { [...] })`
and the host has a status item (Applications, Quit All Applications, the
host's own items, Settings…, Quit) and its General panel gains the Dock and
Menu Bar group: Show in Dock, Show in menu bar (one always stays on) and an icon
chooser with one button per declared icon. Pass `nil` and it has none of that.

**Updates.** A suite updates as one bundle. A host with a Sparkle updater calls
`quitsHelpersBeforeInstalling(with: <AppUpdater>)` so every helper running from
its bundle is quit, by pid, before the update replaces it.

**AppleScript.** The host answers the update terms of the toolkit's
`AppUpdatesFeature.sdef-fragment` (`installs updates automatically`, `can
check for updates`, `check for updates`) from `hostScripting.updates`
(`ApplicationSuiteHostScripting`): set it to the host's `AppUpdatesFeature`,
and compose the host's `Scripting.sdef` from `StandardSuite.sdef-fragment`
and that fragment, with `NSAppleScriptEnabled` and `OSAScriptingDefinition` in
its Info.plist. With no feature the properties read false and the command
returns an error.

**The environment a helper gets.** The launcher opens a helper with
`/usr/bin/open -g -n` and an empty environment, so the helper has the user
session's standard environment and the host's `APP_TEST_HOME` alone, never
the rest of the host's.

**The bundle layout.** The host's build copies each built helper, whole, to
`<Host>.app/Contents/Helpers/<Helper>.app` and the daemon to
`<Host>.app/Contents/Library/LoginItems/<daemon>.app`, before the host is
signed. Copy with `ditto` in a script phase, as the sample's
`SampleSuiteHostApp` template does: a copy-files phase strips the headers of a
helper's own embedded frameworks and breaks their signatures. Make the helpers
and the daemon dependencies of the host target with `embed: false` and
`link: false` so they are built first.

## 3. A helper

A helper is an ordinary app target, built to its own bundle and nested in the
host. Start a new one from the helper type:

```swift
ApplicationSuiteHelperAppDelegate(definition: definition, helperName: "<HelperA>").run()
```

It is a Dock app with the standard main menu, a settings window in the suite's
layout and no status item, and it runs the same whether the host launched it
or it was opened directly. An existing app that keeps a delegate of its own
joins instead with `ApplicationSuiteMembership.openRequiredMainBundle(...)`
before it reads any setting, then builds its settings window through the
membership (`settingsCoordinator`, `listedPanels`), binds Settings…
(`bindSettingsMenuItem(in:)`) and, with a daemon, makes its controller with
`makeDaemonController(...)`. Either way the app's own panels follow the
suite's System and Appearance headings; file one with
`ApplicationSuiteSettingsLayout.own(<panel>, under: ApplicationSuiteSettingsLayout.featuresHeading)`.

The host launches a helper by the URL of the copy inside its bundle, never by
bundle id, and never starts a second copy of one already running from that
URL. A helper's command-line tool goes in its own `Contents/Helpers/<cli>`
(never `Contents/MacOS`, where a lower-case CLI and its app are one name on a
case-insensitive disk).

## 4. A daemon

The daemon is optional. Declare it with `daemonName` (and its default run mode)
and build it as an app bundle with no Dock icon (`LSUIElement`), copied to
`<Host>.app/Contents/Library/LoginItems/<daemon>.app`. Its `main.swift` runs the
suite's listener:

```swift
let definition = ApplicationSuiteDefinition.mainBundle!   // the daemon's Info.plist names the suite too
try ApplicationSuiteDaemonListener(definition: definition).run()
```

`ApplicationSuiteDaemonListener` listens on the login item's one Mach service
(its bundle id, `definition.daemonMachServiceName`), admits only callers signed
by the suite's team (`teamRequirement(teamIdentifier:)`, the team read from the
App Group's prefix), answers status and attach calls, and exits on its own in
*While Apps Are Running* mode. A daemon with protocols of its own serves each
on an anonymous `NSXPCListener` and hands its endpoint out by name through the
suite listener (`publish(service:endpoint:)`); callers fetch it with
`ApplicationSuiteDaemonClient.serviceEndpoint(named:)`, which does not count as
an attached app. **It fails closed:** when the App Group id has no team prefix,
`init(definition:)` throws `ApplicationSuiteDaemonListener.SetupError.noTeamIdentifier`
rather than admit every process in the session, unless the caller passes
`allowsAnyCaller: true` (`codeSigningRequirement(for:allowsAnyCaller:)` is the
one place that decides). Use the designated initializer (`listener:version:runMode:codeSigningRequirement:idleExitDelay:exitProcess:`)
when the daemon must shut down in order, passing `exitProcess: { raise(SIGTERM) }`.

**Registration.** Only the host registers the daemon, at launch, as a login
item: `SMAppServiceDaemonRegistration` calls `SMAppService.loginItem(identifier:)`
with the daemon's bundle id, and writes nothing in `~/Library/LaunchAgents`.
Only the bundle holding a login item can ask `SMAppService` about it, so the
host publishes the status in the shared preferences and a helper reads it
there. The user may have to approve the login item in System Settings > General
> Login Items; the app then shows one alert with Open Login Items Settings.
`ApplicationSuiteDaemonControllerFactory` builds the same controller for the
app types and for a membership.

**XPC.** Every app holds one `ApplicationSuiteDaemonClient` over
`ApplicationSuiteMachServiceConnector` (`NSXPCConnection(machServiceName:)`
with the definition's name), attaches at launch, and reconnects after the
daemon restarts. A command-line tool reads the daemon's state without an app
through `ApplicationSuiteDaemonProbe` and never registers anything.

**Run modes** (`ApplicationSuiteDaemonRunMode`), a shared setting
(`application_suite.daemon_run_mode`) shown in every app's System › Daemon
panel. How each starts the daemon:

- **At Login** (`at-login`): the host registers the login item (at its first
  launch, and whenever it finds it not registered), launchd starts the daemon
  at every login, and the daemon stays up with every app quit.
- **While Apps Are Running** (`while-apps-run`): the first app to start
  attaches over XPC, which starts the daemon on demand through its Mach
  service and tells it the mode; it exits 10 seconds after the last attached
  app goes, and the next app's call starts it again. Started at login with
  no app, it exits at once (below).
- **A change of mode** reaches the running daemon and every open app at once,
  in both directions, with nothing reinstalled or unregistered.

Both keep the login item registered, because its Mach service exists only
while it is; so launchd still starts the daemon at login in either mode. In
While Apps Are Running the listener tells that login start from an app's
start on demand: an app's queued XPC message arrives as soon as the listener
resumes, a login start brings none. With no connection within
`startAttachWindow` (2 seconds) of `resume()`, the daemon exits then, not
`idleExitDelay` later; a connection in the window leaves the idle exit in
charge. Exit with status 0, which launchd's keep-alive for a login item does
not restart (`ApplicationSuiteDaemonModeStartTests`).
With nothing stored, the definition's `daemonDefaultRunMode` applies.

**Under a scratch home** nothing registers or connects, unless an app opts in
(`connectsToDaemonUnderTestHome`, or `registersDaemonUnderTestHome` for a live
check).

A suite without a daemon has none of this: no Daemon panel, no registration,
no connection.

## 5. The sandbox option

Set `isSandboxed: true`. Then:

- every app and the daemon carry `com.apple.security.app-sandbox` and the App
  Group;
- the daemon's bundle id is `<group id>.<daemon lower-cased>`, so a sandboxed
  app can reach its Mach service; `validate()` checks it;
- the data area, the shared preferences and the per-app preferences files are
  the same paths as unsandboxed: they are computed from the home and the group
  id, and a path-named defaults suite inside the group container is allowed to
  a sandboxed app (never name one `<group id>.plist`, which is the group's own
  suite);
- every bundle is team-signed: containermanagerd refuses an ad-hoc signed
  group container.

`SampleSuite` shows both shapes from one source: the `SampleSuite`,
`SampleHelper`, `SampleHelperTwo` and `SampleDaemon` targets unsandboxed
(`Resources/SampleSuite.entitlements`, `SampleHelper.entitlements`), and
`SampleSuiteSandboxed`, `SampleSandboxedHelper` and `SampleSandboxedDaemon`
sandboxed (`Resources/SampleSandboxed.entitlements`, compiled with
`SAMPLE_SUITE_SANDBOXED`, the daemon's bundle id starting with the group).
Its tests (`SampleSuiteTests`) launch the built apps of each and watch a
shared setting and the daemon cross between processes.

## 6. Bringing existing apps in

An app that shipped on its own before joining a suite changes its bundle id,
which orphans what macOS keys to the old id. List the old ids in
`ApplicationSuiteRetiredIdentifiers` and the suite's secure shared settings
are found under them (`RecoveringKeychainLocation`: copied to the new place,
the old item left); an app's own secret store can wrap its service the same
way (`RecoveringSecretStore`). The rest — the old support folder, the old
defaults domain, the TCC grants, the launch-at-login registration, WebKit's
per-bundle-id extension storage — is the suite's own migration to carry or
report: the toolkit's apps never read an old location.
