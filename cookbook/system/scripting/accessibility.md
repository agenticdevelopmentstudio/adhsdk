
The scripting primitives draw nothing, but the same contract makes every app
drivable through the accessibility API, and this recipe owns its rules:

- **Identifiers** follow `<feature>.<element>[.<id>]`, the optional `<id>`
  telling apart repeated elements (one per row or per pane), are unique within
  a window, and are never renamed once shipped, because scripts and UI tests
  address them.
- **Menus.** The menu-accessibility helper gives every item of the main menu
  and the status-item menu an identifier from its path (`menu.<top>.<item>`,
  kebab-case English titles, so the identifier does not change with the
  language), and keeps doing so for items the platform adds after the menu is
  built by watching the menu's item-added notification.
- **The audit.** The accessibility audit walks a running app by process id
  (`AXUIElementCreateApplication`, never System Events) and prints JSON
  findings: an interactive element with no role, label, identifier, readable
  value or action, and an identifier repeated within one window. A secure
  field's value is never read or printed. The system's own menu and the
  window server's own items are left out.
- **Privacy UI** keeps full accessibility (labels, roles, identifiers,
  keyboard); only scripting excludes it, and a secret's value stays hidden
  from accessibility as a secure field hides it.
