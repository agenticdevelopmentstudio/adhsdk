
**Decision**: The switches and the icon are per-app settings of the host (`application_suite.shows_in_dock`, `application_suite.shows_in_menu_bar`, `application_suite.menu_bar_icon`).
**Rationale**: Only the host has a status item; the keys are outside the suite's shared key set, so they stay in the host's own folder.
**Approved**: pending

**Decision**: The Dock switch is applied with `NSApplication.setActivationPolicy` (`.regular` / `.accessory`).
**Rationale**: It is the platform's way to show or hide an app's Dock icon at run time with no relaunch.
**Approved**: pending
