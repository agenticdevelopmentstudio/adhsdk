
- **Override urgency with no stored set**: answers that urgency's built-in default.
- **`items` with an empty list**: presents nothing, like `hide`, but keeps the given snooze and dismiss options.
- **Escalation**: `hide` uses the effective (escalated) urgency's options; `style` and `items` ignore escalation, because the override is explicit.
- **Error states of a dependency**: none.
- **Offline or disconnected state**: not applicable.
