
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| host | `AgentHost` | required | Injected into `AgentHandlers.init(host:)`; supplies agents, sessions, turns, tools |
| registry | `ModelRegistry` | required | Injected into `ModelHandlers.init(registry:)` |
| `AgentHandlers.defaultToolCaller` | String | `external` | Caller a tool sees when the request names none; it labels the activity entry only |
| external permission set | name | `external` | The permission set every `POST tools/<name>` call is gated with, whatever the caller |
| `limit`, `agent`, `session` query | Int, String, String | absent | Filter `GET activity` |
| `by` / `caller` body | String | absent | Optional label on an approval resolution / an undo |
| mount point | server choice | example host (roosterd): `/agent` and `/models` | The server strips the mount and passes the remaining segments as `HandlerRequest.path` |
| `agent` query | String | absent | Filters `GET sessions` by agent id |
| `role` query | String | required on resolve | Role looked up by `GET resolve` |

There are no environment variables or settings keys in this component. The handlers set no timeout; the approval timeout (120 s) belongs to the host's gate, and `RemoteAgentTools` waits up to 180 s for a reply, which must exceed it.

