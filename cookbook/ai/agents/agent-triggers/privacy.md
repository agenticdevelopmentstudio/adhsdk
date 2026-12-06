
- **Data collected**: `TriggerInput.payloadJSON` is the host's arrival data and goes into the user message of the run's session and to the model.
- **Storage**: The session and its messages are stored by the host's agent store, like any session.
- **Transmission**: The message goes to the model the agent uses; the host decides what it puts in `payloadJSON`.
- **Retention**: Not set by this contract; the session lives until the host deletes it.

