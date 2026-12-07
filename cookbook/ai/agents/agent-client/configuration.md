| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `transport` | `any AgentTransport` | none, required | The carrier for requests and both streams; the only argument of `AgentClient.init(transport:)` |
| `limit` | `Int` | none, required | `activity(limit:agent:session:)`; -1 returns every entry |

The client reads no setting, environment variable or file.
