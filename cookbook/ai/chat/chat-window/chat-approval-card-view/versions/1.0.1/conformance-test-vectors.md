| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| chat-approval-001 | header-line | Tool `update_overrides` | Header reads `⚠ Approval needed · update_overrides` in warning color |
| chat-approval-002 | summary-line | Summary `Add override: source = ci, level = error → Full Screen` | Shown beneath the header |
| chat-approval-003 | reason-line | Reason `you asked for CI failures to be full screen from now on` | `“you asked for CI failures to be full screen from now on”` in secondary color |
| chat-approval-004 | reason-line | Reason nil, then empty | No reason line |
| chat-approval-005 | pending-buttons, approve-prominent | Pending state | `Deny` then `Approve`, right-aligned; `Approve` prominent |
| chat-approval-006 | approve-no-key-equivalent | Pending card in a window with a composer | Return does not activate `Approve` |
| chat-approval-007 | buttons-invoke-host | Click `Approve` | `onApprove` receives the card's message once; state unchanged |
| chat-approval-008 | buttons-invoke-host | Click `Deny` | `onDeny` receives the card's message once |
| chat-approval-009 | buttons-single-shot | Click `Approve`, then try `Deny` | Second click does nothing; both disabled |
| chat-approval-010 | buttons-need-callbacks | No `onDeny` | `Deny` shown disabled |
| chat-approval-011 | resolved-line-approved, local-user-name | State approved by `user` | `Approved by you` in place of the buttons |
| chat-approval-012 | resolved-line-approved | State approved by `rooster-cli` | `Approved by rooster-cli` |
| chat-approval-013 | resolved-line-denied | State denied by `user` | `Denied by you` |
| chat-approval-014 | resolved-line-denied | State denied by `rooster-cli` | `Denied by rooster-cli` |
| chat-approval-015 | resolved-line-expired | State expired | `Expired` |
| chat-approval-016 | self-expiry | Pending card with deadline 2 s ahead; wait 3 s | Shows `Expired`; buttons disabled or gone |
| chat-approval-017 | self-expiry | Pending card whose deadline is in the past | Shows `Expired` at once |
| chat-approval-018 | host-state-authoritative | Locally expired card; host sends approved by `user` | Shows `Approved by you` |
| chat-approval-019 | resolved-header-stays | Pending then approved | Header, summary and reason unchanged |
| chat-approval-020 | card-chrome, width-cap | Offered 600pt | 1pt warning border at 45%, 6% fill, 8pt radius; width 510pt |
| chat-approval-021 | accessibility-identifiers | Pending card | Buttons carry `chat-approval.approve` and `chat-approval.deny` |
| chat-approval-022 | theme-responsive | Theme changes | Colors and fonts update without re-creation |
