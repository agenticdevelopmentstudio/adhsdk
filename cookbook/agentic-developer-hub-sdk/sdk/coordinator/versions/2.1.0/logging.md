
`PersonaChatCoordinator` conforms to `Loggable` (OSLog, category
`PersonaChatCoordinator`). It logs only what has no caller to throw to
and no event to emit: posting the result of a device tool call or a
device delegation (the log names which), a `device_delegate` block it had
to ignore, and usage it had to drop or fold to fit adh's limits.

- **Refused result** (`error`): a non-2xx reply from `.../tool_results`.
  The kind of call, the call id and the status are `.public`; the first
  1,024 bytes of the reply are `.private`, since adh's validation message
  can echo what the tool or role returned.
- **Failed post** (`error`): the transport threw. The kind of call, the
  call id and the error's description are `.public`.
- **Undecodable delegation** (`error`): a `device_delegate` block with no
  call id or provider kind, which cannot be answered and is ignored. The
  decoding error is `.public`; it names the missing key or the
  mismatched type, not the task's text.
- **Folded usage** (`notice`): a delegation reported more than 32 usage
  entries, and the extra ones were summed into the kept ones. The number
  folded, how many had no kept entry of their provider and model, and the
  call id are `.public`.
- **Dropped usage** (`error`): a delegation's usage entries that adh would
  refuse whatever their counts (an unknown provider kind or an empty model).
  The count and the call id are `.public`.

Everything else is surfaced only through `InboundEvent` values and thrown
`PersonaChatError` values, never written to a log. `SSEParser` logs nothing.

