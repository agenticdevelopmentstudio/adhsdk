| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `agent.chat.model` | `Model: %@` | Config bar |
| `agent.chat.model.label` | `Model:` | Config bar label |
| `agent.chat.model.unknown` | `—` | Config bar before the agent is read |
| `agent.chat.model.role` | `%1$@ · %2$@` | Config bar: role display name, then the entry |
| `agent.chat.new-session` | `New Session` | Button |
| `agent.chat.choose-model` | `Choose Model…` | Button |
| `agent.chat.settings` | `Agent Settings` | ⚙ button's label and tooltip |
| `agent.chat.title` | `%1$@ — %2$@` | Window title |
| `agent.chat.session-title` | `Chat` | Title of a session the window creates |
| `agent.chat.status.started` | `Session started %@` | Status row |
| `agent.chat.status.change` / `agent.chat.status.changes` | `%d change` / `%d changes` | Status row |
| `agent.chat.status.waiting` | `%d waiting for approval` | Status row |
| `agent.chat.status.working` | `Working…` | Status row |
| `agent.chat.status.tokens` | `%1$@ in · %2$@ out` | Status row |

`none`, `Removed model` and `<name> (disabled)` are `AgentModelChoiceStrings`'; the refusal texts are `AgentActivityText`'s; `Model changed to %@` is `AIChatViewModel`'s. Model names, summaries and reasons are data and are not translated.
