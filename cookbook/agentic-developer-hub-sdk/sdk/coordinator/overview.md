
`PersonaChatCoordinator` is the Apple implementation of the
`persona-chat-coordinator` ingredient of the persona-chat ([adhsdk.ingredient.chat.modes.persona-chat](cookbook:447d0e33-c66e-4bf9-8511-e7823bdbcf9b)) recipe: a `Backend`-conforming actor that
turns a chat UI's `send`/`inboundEvents` contract into calls against adh's
chat API. adh orchestrates the turn — it resolves the persona from its slug,
assembles the prompt, reads and writes history, calls the provider, and
streams the reply — so the coordinator itself holds no history, no prompt,
and no credentials of its own (a host supplies them through an `Authorize` closure or a `PersonaChatCredentials` source). When the host gives it a `deviceID` and a `deviceTools` handler, it also answers the persona's `device_tool_call` events: it runs the tool beside the stream and posts the result to adh's `tool_results` endpoint. With a `deviceDelegate` handler it also answers `device_delegate` events, running a delegated role's task on this device and posting the role's answer, with the usage it reports, to the same endpoint. It lazily creates one adh conversation per instance,
posts each outgoing message with no history attached, and translates the
resulting Server-Sent Events stream (`open`, `status`, `token`,
`tool_call_started`, `tool_call_completed`, `device_tool_call`, `device_delegate`, `done`, `error`) into
`InboundEvent` values a consumer such as `ChatViewModel` can render.

`SSEParser` is its private, single-purpose collaborator: an incremental
reader that turns raw byte chunks into complete `event:`/`data:` blocks,
buffering across chunk boundaries so a block split mid-word or
mid-separator is never truncated or duplicated.

