
- **Empty steps**: With `steps` empty the component MUST render an empty list: no items and no connectors. No empty-state text is defined.
- **Single step**: A single step MUST render with no connector (vector step-track-010).
- **Negative current**: `current` of -1 MUST leave every step `todo` (vector step-track-005). Any other negative number behaves the same, because no index is below or equal to it.
- **Current past the end**: `current` equal to or greater than the number of steps MUST leave every step `done` and carry no `aria-current` (vector step-track-006).
- **Non-integer current**: A fractional `current` such as 1.5 is not rejected: steps 0 and 1 are `done`, no step is current, and none carries `aria-current`. The source neither validates nor documents this; the site renderer's adapter accepts only integer indexes or step names before it calls the component.
- **Failed with no current step**: `failed` with an out-of-range `current` has no effect (vector step-track-011).
- **Duplicate step names**: Duplicate names MUST each render their own item; the key combines the index and the name, so it does not collide.
- **Step list changes between renders**: A change to `steps` or `current` MUST show on the next render with no stale state, because the component holds none.
- **Long step names**: A long name MUST stay on one line within its step and push the step onto the next row of the track rather than breaking mid-step. A single name wider than the whole row is not shrunk or truncated and may overflow its container; the source defines no truncation.
- **Many steps**: There is no cap on step count; the row wraps as needed. A connector can sit at the end of a line or the start of the next, because connectors are ordinary flex items between steps.
- **Concurrent access**: Not applicable: the component is a synchronous render of props with no state, timers or shared data.
- **Error states and offline**: Not applicable: the component makes no network or storage calls. A run that failed is reported by the host through `failed`; the component does not detect failure.

