
| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `personaSlug` | `String` | *(required)* | Persona to converse with; adh resolves everything else — display name, avatar, model, system prompt — from this slug. |
| `baseURL` | `URL` | *(required)* | Root of the adh chat API, e.g. `https://adh.example.com/api`; `v1/chats`, `v1/chats/<id>/messages` and `v1/chats/<id>/tool_results` are appended to it. |
| `authorize` | `Authorize` (`@Sendable (URLRequest) async throws -> AuthorizedResponse`) | *(required)* | Credential-attaching transport injected by the host; the coordinator never constructs or stores credentials itself. |
| `model` | `String?` | `nil` | Overrides the persona's configured model for the conversation this coordinator creates; omitted from the request entirely when `nil`. |
| `participantID` | `String?` | `nil` (resolves to `personaSlug`) | Identifies the persona in every `InboundEvent` the coordinator emits. |
| `onStatus` | `(@Sendable (TurnStatus?) -> Void)?` | `nil` | Receives turn-phase transitions in addition to the `statusChanged` event; cleared with `nil` when a turn ends. |
| `deviceID` | `String?` | `nil` | Identifies this device to adh (1 to 64 characters); sent as `device_id`, which makes adh offer device tools. Omitted when `nil`. |
| `deviceTools` | `DeviceToolHandler?` | `nil` | Runs each `DeviceToolCall` and returns a `DeviceToolResult`; with none set every call is answered with a `no_handler` failure. |
| `deviceDelegate` | `DeviceDelegateHandler?` | `nil` | Runs each `DeviceDelegateCall` (a role task adh delegates to this device) and returns a `DeviceDelegateAnswer`, the role's text plus the usage it spent; with none set every delegation is answered with a `no_handler` failure. The `deviceTools` handler never answers a delegation. |
| `credentials` (second initializer) | `any PersonaChatCredentials` | *(required for that initializer)* | Replaces `authorize`; supplies the bearer token per request. The initializer also takes `session` (default `.shared`). |
| `session` (via `urlSessionAuthorize(session:)`) | `URLSession` | `.shared` | Underlying session used only when a host opts into the coordinator's own default `Authorize` factory instead of supplying one. |

