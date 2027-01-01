| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-activity-001 | glyph-running, running-no-action | State running | `◌` rotating; no Undo; no action text |
| chat-activity-002 | glyph-gear, done-no-action | State done | `⚙` in accent color; action column empty |
| chat-activity-003 | undo-shown-when-undoable | State undoable with an entry id | Enabled Undo button shown |
| chat-activity-004 | undo-invokes-host | Click Undo | The callback receives the row's message once; the row's state is unchanged |
| chat-activity-005 | undo-single-shot | Click Undo twice | The callback is invoked once; the button is disabled after the first click |
| chat-activity-006 | undo-needs-callback | Undoable row, no callback | Undo shown disabled |
| chat-activity-007 | undoable-needs-entry | State undoable, no entry id | Shown as done; no Undo |
| chat-activity-008 | title-line | Tool `set_urgency`, summary `6 notices → fyi` | First line is bold `set_urgency` then ` 6 notices → fyi` in regular weight |
| chat-activity-009 | reason-line | Reason `dependabot bumps are routine; you asked to quiet them` | Beneath the title: `“dependabot bumps are routine; you asked to quiet them”` in secondary color |
| chat-activity-010 | reason-line | Reason nil, then reason empty string | No reason line in either case |
| chat-activity-011 | undone-presentation | State undone | Title struck through in tertiary color; `Undone` at 11pt in the action column; no Undo |
| chat-activity-012 | failed-presentation | State failed with `refused: tool is set to never` | That text in danger color in the action column; no Undo |
| chat-activity-013 | card-chrome | Any row | 1pt border, surface fill, 8pt radius, 8/10pt padding |
| chat-activity-014 | width-cap | Offered 600pt | Width 510pt; leading aligned |
| chat-activity-015 | state-from-message-only | Two equal messages | Identical rendering |
| chat-activity-016 | theme-responsive | Theme changes | Colors and fonts update without re-creation |
| chat-activity-017 | accessibility-identifier | Undoable row | The button carries `chat-activity.undo` |
