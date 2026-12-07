### Construction and loading

- **init-signature**: `AgentActivityViewController` MUST be created with `init(client: AgentClient, labels: AgentActivityLabels)` and MUST own no data and no action beyond those two.
- **window-title**: The controller's `title` MUST be `Agent Activity`.
- **load-all**: When the view appears, the controller MUST load every entry with `client.activity(limit: -1, agent: nil, session: nil)` and show them newest first.
- **reload-on-key**: The controller MUST load again when its window becomes key, replacing the entries it holds, so a change made while it was in the background is shown.
- **host-reload**: The controller MUST offer `reload()`, which loads again as **reload-on-key** does, for a host whose transport reconnected after the feed may have missed items.
- **live-feed**: While the view is loaded, the controller MUST subscribe to `client.activityFeed()`. A `recorded` item MUST insert its entry in time order, or replace the entry with the same id; an `undone` item MUST replace the entry with the same id, so its row turns to Undone.
- **feed-after-load**: Feed items that arrive while a load is running MUST be applied after the load, not lost and not applied first.
- **undo-entries-hidden**: Entries with `undo_of` set MUST NOT be listed. The controller MUST still keep them, so a row's Undone tooltip can name who undid it.
- **unavailable**: When a load throws, the controller MUST show `labels.unavailableText` in place of the table and the toolbar's filter MUST stay as it was; the next key-window load MUST try again.

### Toolbar

- **filter-segments**: The toolbar MUST have a label `Show` and a segmented control with exactly four segments in this order: `All`, `Agent`, `External`, `You`; `All` MUST be selected when the view first appears.
- **filter-actor**: `Agent`, `External` and `You` MUST show only entries whose `actor` is `agent`, `external` and `user`; `All` MUST show every listed entry.
- **search-field**: The toolbar MUST have a search field with the placeholder `Search`.
- **search-match**: A non-empty search MUST keep an entry when the text is found, ignoring case and diacritics, in its tool, its summary, its reason, its caller's raw name (`agent_id`) or that name's label. Leading and trailing whitespace in the search MUST be ignored.
- **search-and-filter**: The segment and the search MUST both apply, so an entry must pass both.
- **filter-keeps-load**: Changing the segment or the search MUST NOT reload; it MUST re-filter the entries held.

### Table

- **columns**: The table MUST have three columns, in order `Time`, `By` and `Change`, plus a trailing unlabeled action column.
- **time-today**: The Time cell MUST show `HH:mm` (24-hour, zero padded) for an entry from today, in the user's calendar and time zone.
- **time-older**: An entry from an earlier day MUST show a short date and a short time instead, in the user's locale; the cell's tooltip MUST show the full date and time for every entry.
- **by-cell**: The By cell MUST show `Agent` for actor `agent`, `External` for `external` and `You` for `user`.
- **change-first-line**: The Change cell's first line MUST show the tool name in bold, a space, then the summary in the normal weight.
- **change-second-line**: The second line MUST be built from the parts below, in this order, those that apply, joined with ` · `, in the secondary text color; when no part applies the line MUST be absent:
  1. the approval: `approved by you`, `approved by <label>`, `denied by you`, `denied by <label>` or `expired`, where the approver `user` reads as `you` and any other approver reads as its label;
  2. the caller's label (`labels.caller`) for entries whose actor is `external` or `user`, taken from `agent_id`;
  3. `labels.trigger` of the entry's trigger, when the trigger is set and the label is not nil (for `notice`, by default `on arrival`);
  4. the reason, in curly quotes, when it is not nil and not empty.
- **change-no-reason-text**: A nil or empty reason MUST add no part; the "(no reason given)" text is not shown here.
- **no-selection**: Rows MUST NOT be selectable; their text MUST be selectable for copying.
- **order**: Rows MUST be ordered newest first by `at`, and MUST NOT be user-sortable.

### The trailing cell

- **undo-button**: An entry that is undoable MUST show an `Undo` button; undoable means it has an inverse, no `undone_at`, and no approval outcome of `denied` or `expired`.
- **undone-label**: An entry with `undone_at` MUST show the text `Undone`, with a tooltip naming who undid it and when: `Undone by <label> at <date and time>`, where the label is that of the undoing entry's caller, or `Undone <date and time>` when the undoing entry (`undone_by`) is not held.
- **dash**: An entry that is denied or expired, or that has no inverse, MUST show `—` (an em dash) and no button.
- **undo-call**: Pressing Undo MUST call `client.undo(entry:caller:)` with `labels.undoCaller` as the caller, disable the button while the call runs, and on success mark the row Undone from the returned `UndoResult`.
- **undo-refusals**: A refusal MUST be shown in the row's trailing cell, in place of the button, for 4 seconds, then the cell MUST return to what the entry's state says: `already_undone` as `Already undone`, `conflict` as `Changed since — not undone`, `not_invertible` as `Can't be undone`, `target_not_found` and `not_found` as `The notice is gone`; any other failure MUST show the error's description.
- **undo-already-undone-refresh**: After `already_undone` or `conflict` the controller MUST reload the entries, because another client changed them.

### Empty state

- **empty-state**: When no entry is listed because the log is empty, the table MUST be replaced by the text `Nothing yet. Changes the agent, an external model or you make to notices show up here, and each can be undone.`
- **empty-vs-filtered**: When entries exist but the segment and the search hide all of them, the controller MUST show a plain `No matching changes.` line and MUST NOT show the empty-state text.

### Labels

- **labels-type**: `AgentActivityLabels` MUST be a `Sendable` struct holding `caller: (String) -> String`, `trigger: (String) -> String?`, `undoCaller: String` and `unavailableText: String`.
- **labels-default**: The default labels MUST return a caller name unchanged, map the trigger `notice` to `on arrival` and every other trigger to nil, use `undoCaller` `Agent Activity` and an `unavailableText` of `The agent isn't available.`.
- **labels-host-override**: A host MUST be able to replace every member; Rooster replaces `caller` (`rooster-cli` as `rooster CLI`, `rooster-app` as `Rooster app`), `undoCaller` (`Rooster app`) and `unavailableText`.

### Row model

- **row-model-pure**: `AgentActivityRowModel` MUST be a pure value type, created from an entry, the undoing entry when held, and the labels, and exposing the By text, the Time text for a given date and calendar, the Change lines, the trailing kind (`undo`, `undone` with its tooltip, `none`), and a function that says whether it matches an actor filter and a search string.
- **row-model-no-ui**: The model MUST NOT import AppKit and MUST NOT call the client.

### Side effects

- **no-writes**: The view MUST make no request other than the load and Undo, and MUST write no file, setting or secret.
