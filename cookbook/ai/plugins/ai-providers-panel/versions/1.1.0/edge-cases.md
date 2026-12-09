
- A configuration whose template no longer resolves (the plugin was removed
  or the template renamed): the editor shows the Name row only and is titled
  with the configuration's name; deleting it still clears its stored key
  through the plugin's shared fields (**providers-panel-remove-clears-values**).
- A rename to empty or whitespace-only text: ignored; the stored name stays
  (**providers-panel-rename**).
- A rename to a name another configuration already has: the name is made
  unique (**providers-panel-rename**).
- The Test Chat chooses a model: it writes the same model setting the
  "Default Model" row shows, and the row refreshes
  (**providers-editor-default-model-row**).
- The − button pressed with nothing selected: the panel refuses with the
  platform's refusal feedback and asks nothing
  (**providers-panel-remove-confirm**).
- The deleted configuration was the first row: selection moves to the new
  first row; when it was the last configuration, nothing is selected and −
  is disabled.
- With registry options, a role held by two entries (set by another tool or process): the Roles page shows the first enabled holder in list order, and the next `assignRole` leaves only the chosen entry holding it (**providers-roles-page**).
- The only holder of a role is disabled: the role's popup shows "None" because disabled entries are not offered, and the Roles row's subtitle still lists the role until the entry stops holding it (**providers-roles-row**).
- A probe or test finishes after the entry was removed: the result is ignored (**providers-status-dots**).
- A Test pressed twice: the button is disabled while a test runs, so the registry sees one call (**providers-connection-group**).
- Another app changes the registry while the panel is open: the list, the Roles row, the dots, the caption and the Roles page refresh from the registry's change stream, and an editor's in-progress text edits survive (**providers-panel-keeps-panels**).
- The Thinking budget typed as text that is not a whole number: treated as out of range, refused and restored (**providers-thinking-group**).
- The last entry is removed in registry mode: the empty state replaces the editor and the Roles subtitle reads "none assigned" (**providers-empty-state**).
