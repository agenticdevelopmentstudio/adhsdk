
| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| browser-scripting-001 | window-make | `make new browser window` | A web browser window opens behind the front app; the reply is its specifier. |
| browser-scripting-002 | tab-make, tab-url | `make new browser tab at end of browser tabs of browser window 1 with properties {URL:"https://example.com"}`, then read its URL | A second tab loads example.com; `URL` is its address. |
| browser-scripting-003 | tab-selected | Set `selected of browser tab 2 of browser window 1` to true | The second tab is the window's front tab. |
| browser-scripting-004 | navigation | `go back browser tab 1` after a second page | The tab shows the first page. |
| browser-scripting-005 | page-commands | `evaluate JavaScript "1+1" in browser tab 1` with evaluation off | A script error naming the Settings switch. |
| browser-scripting-006 | private-no-history | Make a private window, load a page in it, read `history items of browser window 1` and `URL of history items` | Empty, and the page is not among the application's history items. |
| browser-scripting-007 | hidden-make, hidden-enabled | Make a hidden item with selector ".ad", set `enabled` false, then delete it | The item appears, turns off, then is gone. |
| browser-scripting-008 | history | `delete history item 1`, then `clear history` | The newest visit goes, then every visit. |
| browser-scripting-009 | window-make | Set `private of browser window 1` | `errAEEventFailed`; the window is unchanged. |
