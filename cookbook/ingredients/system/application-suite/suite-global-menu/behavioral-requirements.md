
**The status item**

- **declared-shows-status-item**: A host that declares the global menu MUST create exactly one status item at launch while its menu bar switch is on.
- **undeclared-no-status-item**: A host that does not declare it MUST create no status item, at launch or later.
- **status-menu-order**: The status item's menu MUST hold, in order: an `Applications` section header; one item per installed helper with its icon; a separator; `Quit All Applications`; the host's own items, when it has any, between separators; a separator; `Settings…` (⌘,); a separator; `Quit <host name>` (⌘Q).
- **status-menu-actions**: The status menu's helper items and Quit All Applications MUST do what the Applications menu's do; Settings… MUST open the host's settings window and Quit MUST quit the host.
- **status-menu-identifiers**: The items' identifiers MUST be `status-item.applications.<slug>`, `status-item.quit-all-applications`, `status-item.settings` and `status-item.quit`.

**The switches**

- **switch-defaults**: With nothing stored, both switches MUST be on.
- **dock-switch**: The Dock switch on MUST make the host a regular app (Dock icon, Cmd-Tab entry); off MUST make it an accessory app (neither).
- **menu-bar-switch**: The menu bar switch on MUST show the status item; off MUST remove it.
- **at-least-one**: Turning one switch off while the other is off MUST turn the other on, silently (no alert), so no state has both off; turning one off while the other is on, or turning one on, MUST leave the other as it is.
- **apply-live**: Each change MUST apply at once in the running host, with no relaunch.
- **switches-kept**: Both values MUST be stored in the host's own (per-app) settings and applied at the next launch; a stored state with both off MUST be read as menu bar on.

**The icon chooser**

- **icon-row**: The chooser MUST show one button per declared icon, in declared order, each showing its icon's image.
- **icon-choose-live**: Clicking a button MUST choose its icon and the status item MUST show it at once.
- **icon-border**: The chosen icon's button MUST have a border and no other button one.
- **icon-default**: With no stored choice, or a stored choice no longer declared, the first declared icon MUST be chosen.
- **icon-kept**: The choice MUST be stored in the host's settings and restored at the next launch.
- **icon-dims**: With the menu bar switch off the chooser MUST be disabled and keep its choice.
- **icon-identifiers**: Each button's accessibility identifier MUST be `settings.general.menu-bar-icon.<icon id>` and its label the icon's name.

**Helpers**

- **helpers-none**: A helper MUST have no status item and its General none of these controls.
