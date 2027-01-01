| State | Appearance change |
|-------|------------------|
| Loading | The bar reads `Model: —`, `Choose Model…` is disabled; the transcript shows the session's history once loaded |
| Empty | No session yet, or a session with no messages: the empty state with its suggestion chips |
| Conversation | The transcript; the status row reads `Session started …` with the counts and tokens |
| Streaming | The status row reads `Working…` and the tokens; the composer's stop button shows |
| Failed turn | An error row with Retry |
| Creating session | After the first send: the composer is disabled until the session answers; during New Session the button is disabled |
| Saving model | The popover closes; the bar updates when the save is read back |
| Unavailable | The agent cannot be read: `Model: —`; a send reports the host's error as an error row |
