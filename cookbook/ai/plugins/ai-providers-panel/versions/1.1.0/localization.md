
The panel routes none of its user-facing strings through a localization
mechanism; they are hardcoded English literals:

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none — hardcoded literal) | `AI Connections` | The panel's title |
| (none — hardcoded literal) | `Connections` | The sidebar's heading |
| (none — hardcoded literal) | `Add a provider` / `Remove the selected provider` | The footer buttons' tooltips |
| (none — hardcoded literal) | `Delete “<name>”?` | The delete confirmation's message |
| (none — hardcoded literal) | `This removes the configuration and its stored settings, including any API key.` | The delete confirmation's explanation |
| (none — hardcoded literal) | `Delete` / `Cancel` | The delete confirmation's buttons |
| (none — hardcoded literal) | `1 plugin failed to load` / `<n> plugins failed to load` | The load-failures row's title |
| (none — hardcoded literal) | `Name` | The editor's name row label |
| (none — hardcoded literal) | `Default Model` | The editor's default model row label |
| (none — hardcoded literal) | `<provider> - <LLM> - <config type>` | A configuration panel's subtitle; the separator is a literal |
| (none — hardcoded literal) | `<provider>, <LLM>, <config type>` | The configuration editor's title; the `, ` separator is a literal |
| (none — hardcoded literal) | `Choose Model…` | The Test Chat's button that opens the popover model chooser |
| (none — hardcoded literal) | `Test Chat` | The caption over the Test Chat card under a configuration's editor |
| (none — hardcoded literal) | `Models` | The sidebar's heading in registry mode |
| (none — hardcoded literal) | `Roles` / `none assigned` | The Roles row's title and its subtitle with no role held |
| (none — hardcoded literal) | `Agents ask for a role, not a model. Changing a role here changes it for every app on this Mac.` | The Roles page's heading |
| (none — hardcoded literal) | `Default` / `Fast` / `Local` / `Embedding` and their summaries | The role catalog's names and summaries (owned by the model registry) |
| (none — hardcoded literal) | `Not assigned. Nothing uses it yet.` / `None` | An unassigned, unused role's summary; a role popup's empty choice |
| (none — hardcoded literal) | `Shared with every Agentic Developer app on this Mac` / ` · used by: <names>` | The editor's caption |
| (none — hardcoded literal) | `Thinking` / `Extended thinking` / `Thinking budget` / `Most tokens the model may spend thinking on one turn.` | The Thinking group |
| (none — hardcoded literal) | `Connection` / `Status` / `Test` / `Testing…` / `Not tested` | The Connection group |
| (none — hardcoded literal) | `✓ reachable · <n> ms · tools ✓ · thinking ✓` / `✗ <message>` | The Status line |
| (none — hardcoded literal) | `Reachable` / `Not reachable: <reason>` / `Checking` | A status dot's accessibility label |
| (none — hardcoded literal) | `No models yet` / `Add Model…` | The empty state |
