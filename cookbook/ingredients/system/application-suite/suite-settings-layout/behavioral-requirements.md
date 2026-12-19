
**Sidebar**

- **system-list**: The System heading MUST come first and hold, in order, General, Accounts, AI Providers, Daemon, Keyboard Shortcuts, Permissions, Secrets.
- **daemon-conditional**: Daemon MUST be listed only when the suite's definition declares a daemon, and its absence MUST leave no row or gap.
- **appearance-list**: The Appearance heading MUST follow System and hold, in order, General, Spacing, Themes.
- **own-panels-after**: A panel an app adds under System or Appearance MUST come after that heading's listed panels; a panel the app files under a heading of its own MUST come after System and Appearance, under that heading as the app spells it, headings in the order the app gives.
- **same-title-kept**: An app panel titled like a listed panel MUST NOT replace or reorder the listed one.
- **one-layout**: The host and every helper MUST build their lists from the same layout, so their System and Appearance lists are identical.

**Cards**

- **shared-card-title**: A card of shared settings MUST be titled exactly `Shared`.
- **app-card-title**: A card of per-app settings MUST be titled with the running app's name from the suite definition.
- **no-empty-card**: A panel MUST NOT show a card it has no rows for.
- **shared-commands**: A key command section the toolkit registers in every app of the suite MUST be listed in the Shared card, its bindings kept in the shared preferences; every other section in the app card, its bindings in the app's own; no command in both.
- **permissions-follow-record**: The Permissions panel MUST put in the Shared card exactly the permissions the permission-sharing record marks shared, and every other permission it shows in the app card; a permission the record does not list is per-app. A record entry names a kind of permission, so Automation is shared whatever app it targets (Automation of iTerm, of Terminal, of any other).
- **menu-bar-group-gone**: Appearance › General in a suite app MUST NOT show the Menu Bar group; the host's icon chooser in General replaces it.
- **one-listed-recipe**: The listed panels MUST be built by one recipe, whether the app starts from the suite's app type or keeps a delegate of its own: General as the app's card (Startup and Window Behavior; a host adds its Dock and Menu Bar group, an app may add its own groups such as Tab Behavior), and every other listed panel split into the Shared card and the app's card.
- **membership**: An app that keeps a delegate of its own MUST be able to join its suite: open its suite settings before any setting is read, install the shared key commands, build its settings window in this layout, and bind its Settings… menu item to the shared command; a panel it adds after launch MUST be filed by the same layout.
