
### reshow

- **reshow-presents**: `reshow(_ notice: Notice)` MUST present the notice now with `rules.style(for:)` (its display override included), whatever its state or expiry, bypassing the evaluated-id check, flood folding and the focus hold.
- **reshow-replaces**: A notice already on screen MUST be replaced, not duplicated.
- **reshow-clears-hidden**: `reshow` MUST remove the id from `hiddenIDs`.
- **reshow-honours-hidden-style**: When the notice's style set has no items, `reshow` MUST present nothing.

### hide

- **hide-removes**: `hide(id:)` MUST take every card of the notice off screen and MUST NOT change any stored state or report a user dismissal.
- **hide-remembers**: `hide(id:)` MUST add the id to `hiddenIDs`, even when the notice was not on screen.
- **hidden-skipped**: While an id is in `hiddenIDs`, `receive`, `restyle` and `reconcile(active:covering:)` MUST NOT present it.
- **hidden-cleared**: An id MUST leave `hiddenIDs` on `reshow`, on `apply` of a state change to any state other than `unread`, and when a `reconcile` no longer lists it among the active notices and its `covering` takes in the last copy of the notice the center saw (an id never seen as a notice has no copy, so any such reconcile clears it). A partial reconcile that does not cover the notice MUST leave it hidden.
- **hidden-in-memory**: `hiddenIDs` MUST live in memory only.

### restyle

- **restyle-on-screen**: `restyle(_ notice: Notice)` MUST route the notice again and replace its cards when it is on screen.
- **restyle-off-screen**: When the notice is not on screen (or is hidden), `restyle` MUST do nothing.

### Unknown ids

- **unknown-id-ignored**: `hide(id:)` for an id the center has never seen MUST only record it in `hiddenIDs`; `restyle` of an unknown notice MUST do nothing; neither may fail.
