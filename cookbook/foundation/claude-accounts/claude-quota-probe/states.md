
Not a visual component. One credential's measurement ends in one of these states:

| State | Reading |
|-------|---------|
| Measured | Percentages, resets and statuses of the windows the reply carried, and each window's burn rate when it has one; no error text |
| Out of quota (429) | The same as measured, with the status `rejected` |
| Refused (401, 403) | Error text `token invalid or expired`, no percentage, no burn rate |
| Answered without windows | Error text `no usage readings in response`, no percentage, no burn rate |
| Not reached | The transport error's text, no percentage, no burn rate |
| Refresh failed | The refresh error's text; no probe sent |
| Refreshed, not stored | The same as measured; the token status says `spent` and what to do |
| Not known to be another login, expired | Error text `can't tell if Claude Code uses this login; not refreshed`; no probe sent |
| Current login expired | Error text `login expired; Claude Code renews it when it next runs`; no probe sent |
| No token | Error text `no saved token`; no probe sent |

