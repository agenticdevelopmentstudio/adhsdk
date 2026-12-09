| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| git-scripting-001 | window-make | `make new git window with properties {path:"/tmp/repo"}` | The repository's Git window opens behind the front app; the reply is its specifier. |
| git-scripting-002 | branch-make, branch-current | `make new git branch at end of git branches of git repository 1 with properties {name:"topic"}`, then read `current` of that branch | `topic` exists and is checked out. |
| git-scripting-003 | changes, commit | Set `staged of git change 1` to true, then `commit git repository 1 with message "m"` | The change is committed; the reply is the commit, subject `m`. |
| git-scripting-004 | branch-delete | `delete` the checked-out branch | `errAEEventFailed`; the branch remains. |
| git-scripting-005 | answers-not-sheets | `undo` with nothing to undo | `errAEEventFailed` naming why; nothing changes. |
| git-scripting-006 | pull-requests | `create pull request git repository 1` in a repository with no GitHub remote | `errAEEventFailed` naming the missing remote; nothing is pushed. |
| git-scripting-007 | busy | A second write while a push runs | `errAEEventFailed`: the window is busy. |
| git-scripting-008 | changes | `delete` an unstaged change | The file is back to its committed contents. |
