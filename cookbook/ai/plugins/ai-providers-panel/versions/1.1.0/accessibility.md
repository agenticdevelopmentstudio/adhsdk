
- The secure text row's copy button is labelled "Copy" and its eye button
  "Show" or "Hide" by state; the field, copy and eye buttons follow each
  other in the key-view loop (per the secure text row).
- The "Default Model" row's caret is described as "Choose a model", and its
  name button takes the row's label as its accessibility title element.
- The editor's title carries the accessibility identifier
  `providers.editor.title`; the model picker's caret and name carry
  `ai-model-picker.caret` and `ai-model-picker.name`, the provider
  picker's popup above them `ai-model-picker.provider`, the Test Chat's
  Choose Model button `ai-chat.choose-model`, and the footer's buttons take
  the prefix `providers.add-remove`.
- The popover model chooser is driven from its filter field with up, down,
  Return and Escape.
- With registry options, each status dot carries the accessibility label "Reachable", "Not reachable: <reason>" or "Checking", and a disabled entry's row has none, so the state is never conveyed by the dot's color or fill alone. The Test button is labelled "Test", the Status line is announced when it changes, and the Roles row is a button labelled "Roles: <names>" that selects the Roles row. The Roles page's popups are labelled with their role's display name.
