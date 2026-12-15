
Every app of a suite shows one settings window laid out the same way: a **System** heading, then an **Appearance** heading, then the headings an app adds of its own. The listed panels are the suite's, in a fixed order, in every app built from the suite's starting type; an app's own panels follow them.

| Heading | Panels, in order |
|---|---|
| System | General, Accounts, AI Providers, Daemon (only when the suite has a daemon), Keyboard Shortcuts, Permissions, Secrets |
| Appearance | General, Spacing, Themes |

Inside a panel, settings are grouped by **scope** under card headings: a card titled `Shared` holds the settings that are one value across the suite (Suite Settings), and a card titled with the running app's name holds that app's own. A panel shows only the cards it has rows for.

| Panel | Shared card | App card |
|---|---|---|
| General | none | Launch at Login, Window Behavior (and the host's Dock and Menu Bar group) |
| Accounts | the hub account | none |
| AI Providers | the connections and the selected one's editor | none |
| Daemon | the daemon | none |
| Keyboard Shortcuts | commands the toolkit registers in every app (a shared section) | commands only this app registers |
| Permissions | permissions the permission-sharing record marks shared | the rest |
| Secrets | Private Words (count, Show Secrets Window…) and Locking | Testing Words (Debug builds) |
| Appearance › General | appearance mode, rounded corners, text size | none |
| Spacing | the ten spacing values | none |
| Themes | the theme list and editor | none |

The Daemon panel's contents (status, Runs, Restart or Start, Open Login Items Settings…) are `system/application-suite/suite-daemon`'s.
