
- **Role/trait**: A table with cells; toggles are switches.
- **Accessibility exposure**: Indicator cells expose their title with on or off; footer buttons are described Add and Remove.
- **Row actions**: Tab never enters the cells, so each row offers its pop-up cells' enabled choices (`<column title>: <choice>`) and each button cell offers itself as custom actions; each control carries them on its cell as well as on itself, because AppKit answers for a pop-up or a button through its cell, and a row view's own custom actions are never asked for.
- **Label requirements**: Columns MUST have titles.
- **Announce state changes**: Selection and toggle changes use the standard table and switch semantics.
- **Minimum tap target**: Rows use the table's standard row height.

