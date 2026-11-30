
- **Data collected**: The component handles the user's message text and the assistant's reply text, plus tool names. It adds no identifier beyond generated `UUID` local ids and invocation ids, and it holds no credential or token.
- **Storage**: In memory only: the current draft, pending local ids, the in-flight local id, the queue of unsent texts and the open tool invocation ids. Nothing is written to disk, and all of it is released with the actor.
- **Transmission**: None by this component. It forwards text to the injected `ChatSession`, which decides whether anything leaves the device. Dropped attachments are never forwarded.
- **Retention**: Queued texts and the accumulated draft are held only until released or cleared. `inFlightLocalID` is held until the turn it names ends.

