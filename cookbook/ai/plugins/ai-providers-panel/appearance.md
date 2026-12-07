
- **Sidebar**: headed "Connections", one row per configuration titled with
  the configuration's name, with the subtitle "Provider - LLM - Config type"
  (see **providers-panel-subtitle**), and a trailing load-failures row when
  plugins failed to load (see **providers-panel-load-failures**). Below the
  list, a footer with + ("Add a provider") and − ("Remove the selected
  provider") buttons.
- **Editor**: a title line reading "Provider, LLM, Config type" (the
  configuration's name when all three parts are empty), then one untitled
  group holding the Name row, one row per template field in the plugin's
  order (secret fields as the secure text row), and the "Default Model"
  model picker row (see **providers-editor-title**,
  **providers-editor-untitled-connection-group** and
  **providers-editor-default-model-row**). The editor is sized to its
  content.
- **Test Chat**: a card captioned "Test Chat" below the editor, at least
  240 points tall, showing the model row with its "Choose Model…" button and
  no provider choice (see **providers-test-chat-model-only**).

- **Registry mode**: With options the sidebar is headed "Models" and its first
  row is "⇆ Roles" with its subtitle ("Default · Fast · Local" or "none
  assigned"); each model row has a leading status dot (filled when reachable,
  hollow with the reason when not, grey while probing, none when disabled).
  Each editor opens with a caption "Shared with every Agentic Developer app on
  this Mac · used by: Rooster, Stenographer", then the connection group, a
  "Thinking" group ("Extended thinking" switch and "Thinking budget" number
  field in tokens with its explanation), a "Connection" group ("Status" line and
  a Test button) and a read-only "Roles" row, then the Test Chat. The Roles page
  is a heading and one row per role: display name and summary on the left, a
  popup of the enabled models on the right. The empty state is a centered "No
  models yet", the host's message and an "Add Model…" button (see
  **providers-roles-row**, **providers-roles-page**, **providers-status-dots**,
  **providers-shared-caption**, **providers-thinking-group**,
  **providers-connection-group**, **providers-editor-roles-row** and
  **providers-empty-state**).
