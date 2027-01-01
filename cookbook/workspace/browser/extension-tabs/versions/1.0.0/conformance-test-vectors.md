
No test covers the adapters by name, except where one is given.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| extension-tabs-001 | pane-is-a-window, tabs-in-bar-order, one-adapter-per-engine | Ask a pane with three tabs for its tabs twice | The same three adapters in bar order, in a normal window |
| extension-tabs-002 | webkit-tabs-only | Ask for the adapter of an engine that is not WebKit's | None |
| extension-tabs-003 | closed-reported, closing-tab-unnamed, active-tab-listed | Close the front tab of two and ask for the tabs and the active tab as WebKit is told | The closing tab is in neither answer |
| extension-tabs-004 | private-window-hidden | A private pane, with an extension not allowed in private browsing | Not visible to it |
| extension-tabs-005 | opened-reported, activated-reported | Open a tab in front | Opened, then activated and selected; the earlier tab deselected |
| extension-tabs-006 | replaced-reported, host-change-rebuilds | Give a tab a new engine on the same profile, then one on another | Replaced; then only a request to make the window again |
| extension-tabs-007 | load-through-the-pane, load-replaces-pending, pending-address | Load a page into a restored tab still waiting for another (`testAnExtensionLoadingAnotherPageIntoAWaitingTabIsRefused` covers the pane's side) | The new page loads at once; the first never does |
| extension-tabs-008 | duplicate-tab | Duplicate a tab showing a page, without asking for it active | A tab on the same address, behind the front one |
| extension-tabs-009 | activate-tab, deselect-ignored | Select a tab behind, then deselect it | It comes forward and stays |
| extension-tabs-010 | window-not-closable | Ask to close the window | The error; the pane stays |
| extension-tabs-011 | window-state, focus-window | Minimize, then ask for normal, then focus | The window goes to the Dock, comes back, and is key |
| extension-tabs-012 | language | A page with `lang="fr"`, then one with French text and no `lang` | French both times |
| extension-tabs-013 | changes-reported, navigation, zoom, close-tab | Reload, go back, zoom to 1.5 and close a tab | Each acts on that tab; the page change is reported |
| extension-tabs-014 | gesture-grants-page, commands-reach-host | Press an extension's shortcut and click its button | The command runs; the extension may read the page in front |

