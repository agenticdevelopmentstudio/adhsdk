
```
+------------------------------------------------------------------+
| <Record> settings                                   [?]  [×]     |
+-----------------+------------------------------------------------+
| General       • |                                                |
| Access          |  <the chosen section>                          |
| Lifespan        |                                                |
| Layout          |                                                |
| --------------- |                                                |
| Danger zone     |                                                |
+-----------------+------------------------------------------------+
| <save error, when there is one>                                  |
|                                            [Cancel]  [Save]      |
+------------------------------------------------------------------+
```

- **Size**: 960 x 736, capped to the window; the same for every section.
- **Header**: the title (`<Record> settings`, e.g. "Site settings") and the
  help control, then the dialog's × (accessible name "Close") at the right,
  which acts as Cancel.
- **Section list**: fixed width on the left, rows of the section's name; the
  Danger zone row under a divider. The chosen row uses the theme's selection
  style.
- **Body**: the chosen section, left-justified, scrolling inside the body when
  taller than it.
- **Footer**: the save error (when present) on its own line above the buttons;
  Cancel then Save at the right.

