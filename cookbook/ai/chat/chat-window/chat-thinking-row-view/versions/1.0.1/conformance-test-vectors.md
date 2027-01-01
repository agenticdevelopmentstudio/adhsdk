| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-thinking-001 | label-streaming | Row with duration absent | Disclosure reads `Thinking…` |
| chat-thinking-002 | label-finished | Duration 3.0 | Disclosure reads `Thought for 3 s` |
| chat-thinking-003 | label-finished | Duration 2.4 | Reads `Thought for 2 s` |
| chat-thinking-004 | label-finished | Duration 2.6 | Reads `Thought for 3 s` |
| chat-thinking-005 | label-finished | Duration 0.2 | Reads `Thought for 1 s` |
| chat-thinking-006 | expanded-while-streaming, disclosure-chevron | Row with duration absent, no host state | Body shown, chevron `▾` |
| chat-thinking-007 | collapses-when-finished | Streaming row, never toggled, duration then set | Body hidden, chevron `▸` |
| chat-thinking-008 | disclosure-toggles | Finished collapsed row; click the disclosure line | Body shown, chevron `▾` |
| chat-thinking-009 | reader-choice-sticks | Streaming row; reader collapses it; duration then set | Stays collapsed |
| chat-thinking-010 | reader-choice-sticks | Finished collapsed row; reader opens it; text then grows | Stays expanded |
| chat-thinking-011 | toggle-reported-to-host | Reader toggles a row | The callback receives the row id and the new state once |
| chat-thinking-012 | initial-state-from-host | Host supplies expanded for a finished row | Body shown; a later duration change does not collapse it |
| chat-thinking-013 | empty-body-no-expansion | Empty text, expanded | Disclosure line only; no rule |
| chat-thinking-014 | text-updates-in-place | Expanded row; text grows by a chunk | New text shown; still expanded |
| chat-thinking-015 | no-bubble-chrome, width-cap | Row offered 600pt | No fill/border/timestamp; width at most 510pt; leading aligned |
| chat-thinking-016 | body-secondary-text, theme-responsive | Theme changes | Body and disclosure colors update without re-creation |
| chat-thinking-017 | accessibility-identifier | Any row | The disclosure control carries `chat-thinking.toggle` |
