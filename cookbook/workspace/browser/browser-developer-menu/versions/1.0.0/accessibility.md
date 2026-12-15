
- **Role/trait**: Native menu bar item, menu and menu items, with the system's
  roles; submenus are the system's submenu items.
- **Label requirements**: Each item's title is its accessibility label; every
  item also carries a stable identifier (`identifiers`).
- **Announce state changes**: The enabled state and checkmark are set on the
  items themselves before the menu opens and after each event, so assistive
  technology reads the current state (`no-auto-enable`).
- **Keyboard navigation**: The menu is reachable from the menu bar by keyboard
  like any menu, and the eight working and deferred shortcuts of
  `safari-shortcuts` are the items' key equivalents.
- **Minimum tap target**: Not applicable: pointer and keyboard driven desktop
  menu items of system size.

