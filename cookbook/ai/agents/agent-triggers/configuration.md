
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `agentId` | String | none | The agent to trigger; an unknown id returns `skipped`. |
| `input` | `TriggerInput` | none | The arrival, supplied by the host. |
| `mode` | `ArrivalMode?` | nil | Overrides the agent's `arrival` for one call. |
| `AgentDefinition.arrival` | `ArrivalMode` | `off` | The mode used when `mode` is nil. |
| `AgentDefinition.deadlineSeconds` | Double | `AgentDefinition.defaultDeadlineSeconds` (2) | How long a `before` run waits before it interrupts the turn. |
| `AgentDefinition.enabled` | Bool | true | A disabled agent is skipped and is not listed by `arrivalAgents()`. |

