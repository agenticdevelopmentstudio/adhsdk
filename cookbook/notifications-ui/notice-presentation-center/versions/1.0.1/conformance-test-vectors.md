
The tests live in `NoticePresentationCenterCommandTests` under the NotificationsUI tests. The recipe is written before the code.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| center-cmd-001 | reshow-presents | A read notice the center already evaluated; `reshow` | The toast presenter shows it. |
| center-cmd-002 | reshow-replaces | A notice on screen; `reshow` | One card, not two. |
| center-cmd-003 | hide-removes, hide-remembers | A notice on screen; `hide(id:)` | The presenter dismisses it; no state change is reported. |
| center-cmd-004 | hidden-skipped | Hide, then `receive` and `reconcile` with the notice active | Nothing is shown. |
| center-cmd-005 | reshow-clears-hidden | Hide, then `reshow` | Shown again. |
| center-cmd-006 | restyle-on-screen | A toast on screen; `restyle` with a display override `.style(.now)` | The alert presenter shows it and the toast is gone. |
| center-cmd-007 | restyle-off-screen | `restyle` of a notice not on screen | Nothing is shown. |
| center-cmd-008 | hidden-cleared | Hide, then `apply` a change to `archived`, then `receive` the notice unread | Shown. |
| center-cmd-009 | unknown-id-ignored | `hide(id: "nope")`, `restyle` of an unseen notice | No crash, nothing shown. |
| center-cmd-010 | reshow-honours-hidden-style | `reshow` of a notice whose override is `.hide` | Nothing is shown. |
