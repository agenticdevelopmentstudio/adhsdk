
| State | Appearance change |
|-------|------------------|
| Default | Composer enabled, empty; send button disabled (no text); status row hidden; no typing indicator. |
| Composer disabled (`isComposerEnabled = false` or session `.responding`) | Composer field shows its disabled appearance, prompt tint drops to `placeholderText`, send button loses its accent tint. |
| Responding (session `state == .responding`) | Composer disabled as above; an animated typing indicator is appended to the transcript (see **typing-indicator-while-responding**). |
| Row selected (`isRowSelectionEnabled == true`) | The selected transcript row draws a selection frame; the component itself takes keyboard focus. |
| Pressed | Not applicable: the send button and composer field own their own pressed/hover visuals; the component sets no pressed state of its own. |
| Focused | The composer field can hold keyboard focus (`isComposerFocused`); when row selection is on, the component itself can instead, governing arrow/Return/letter key handling. |
| Loading | See "Responding" above — the typing indicator is this component's only loading affordance. |
| Empty with an empty state set | Message and suggestion chips centered in the transcript area; no banner, no typing indicator; composer enabled |
| Empty with an empty state set and `.responding` | No empty state; the typing indicator shows as usual |
| Error row with a retry detail | `.error` bubble plus a `Retry` control in the danger color; disabled when `onRetry` is unset |
| Thinking, activity or approval row | Drawn by its own component at the leading edge; see the three row recipes for their states |
| Chip hover / pressed | The platform's pointer feedback; the component adds none |
