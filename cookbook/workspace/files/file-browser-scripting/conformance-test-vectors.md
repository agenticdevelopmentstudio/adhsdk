
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| file-browser-scripting-001 | make-on-folder | `make new file browser window with properties {root:F}`, F a scratch folder | A File Browser window on F; the reply is its specifier. |
| file-browser-scripting-002 | selection | Set `selection` to F/a.txt, then read it | The tree selects a.txt; `selection` is its path. |
| file-browser-scripting-003 | filter | Set `filter` to "b", then read it | The tree shows only matches; `filter` is "b". |
| file-browser-scripting-004 | hides-excluded | Set `hides excluded` to false, then read it | false; excluded items show. |
| file-browser-scripting-005 | expand-collapse | `expand folder F/sub`, then `collapse folder F/sub` | true, then true; the row opens, then closes. |
| file-browser-scripting-006 | root-replaces | Set `root` to G | The window browses G in the same frame; its id changes. |
| file-browser-scripting-007 | delete-closes | `delete file browser window 1` | The window closes. |
| file-browser-scripting-008 | selection | Set `selection` to a path outside the root | `errAEEventFailed`; the selection is unchanged. |
