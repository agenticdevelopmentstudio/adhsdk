
Every setting of a suite's app is either shared (one value for the whole suite) or per-app (each app its own value). The declaration is a shared-settings key set: a key whose name is in it, or starts with one of its prefixes, is shared; every other key is per-app. The suite's set is the toolkit's shared set (the theme, the custom themes, the terminal's look, the AI provider registry and its `aiplugin.config.` values) plus the appearance mode.

The suite settings are a settings storage provider pair a host installs into its settings store:

- **Shared** non-secure settings go to the suite's shared preferences: the group's defaults suite (`UserDefaults(suiteName: <group id>)`), or under a scratch home a preferences file in the scratch data area (`<H>/Library/Group Containers/<group id>/Library/Preferences/ApplicationSuiteSharedPreferences.plist`, never `<group id>.plist`: cfprefsd takes a path-named suite whose file is `<group id>.plist` for the group's own suite and, in a process entitled to the group, uses the real container's file).
- **Per-app** non-secure settings go to a preferences file inside the app's own folder of the data area (`<data area>/<App>/Preferences.plist`).
- **Secure shared** settings go to the Keychain, in the shared access group `com.agenticdevelopmentstudio.shared` (team-prefixed), filed under the suite's id; **secure per-app** settings go to the app's own secure provider.

Another process's change to a shared setting reaches a running app with no relaunch. Key-value observing of a defaults suite reports changes made by other processes, but not for a key whose name holds a dot (`theme.active_theme_id`), which KVO reads as a key path. So every shared write also writes a change stamp, a dot-free key, and each app observes the stamp: when it changes, the app re-reads its shared keys, and publishes the name of each whose value differs from what it last saw.
