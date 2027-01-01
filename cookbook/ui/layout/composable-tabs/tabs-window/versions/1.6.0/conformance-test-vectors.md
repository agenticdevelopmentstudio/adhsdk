
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| composable-tabs-window-controller-001 | window-id | Two windows built for repo ids A and B | Their derived window identifiers are `"projectWindow.A"` and `"projectWindow.B"`; each window's saved frame is independent. |
| composable-tabs-window-controller-002 | default-geometry | Show the window for a project with no prior saved frame | Window frame size is 800×500pt. |
| composable-tabs-window-controller-003 | minimum-size | Attempt to resize the window below 400×300pt | Window stops at 400×300pt. |
| composable-tabs-window-controller-004 | frame-persistence | Move/resize the window, close it, build a new window for the same project id and show it | New window opens at the previously saved frame. |
| composable-tabs-window-controller-005 | standard-window-controls | Inspect the shown window | Close, minimize, and zoom controls are present and enabled; window is resizable by the user. |
| composable-tabs-window-controller-006 | window-title | Project display name is `"Zorkapp"` | Window title reads `"Zorkapp"`. |
| composable-tabs-window-controller-007 | unified-toolbar | Inspect the shown window's toolbar | Toolbar style is unified; item order is flexible space, search, help. |
| composable-tabs-window-controller-008 | tab-group-creation | Top and left edges enabled; create a new project tab | A new group has one member on top and one on left, same title, same working directory; the top member is selected. |
| composable-tabs-window-controller-009 | group-close-scope | Two-member group (top, left); request close on the top member | Both the top and left members are removed. |
| composable-tabs-window-controller-010 | last-group-guard | Exactly one tab group exists; request its close | The group remains; tab count is unchanged. |
| composable-tabs-window-controller-011 | last-edge-guard | Only the top edge is enabled; request disabling it | The top edge remains enabled. |
| composable-tabs-window-controller-012 | edge-top-up | Two groups exist, only the top edge enabled; enable the right edge | The right edge gains one member per existing group, each seeded from the current active tab's arrangement with fresh node ids — none of the new members reuses a node id from the tab they were seeded from. |
| composable-tabs-window-controller-013 | title-tab-fallback | No tab-item data source is supplied; a tab titled `"Tab 2"` is created | The tab renders as a plain title button reading "Tab 2". |
| composable-tabs-window-controller-014 | arrangement-mirroring | Two tabs exist; drag a divider in the active tab | The other tab's split adopts the same shape and sizes, with its own node ids preserved. |
| composable-tabs-window-controller-015 | structural-change-persistence | Reorder a tab | The project's tab layout is persisted synchronously with the new order. |
| composable-tabs-window-controller-016 | focused-leaf-debounce | Change focused leaf twice within 100ms | Only one persist occurs, at least 250ms after the second change. |
| composable-tabs-window-controller-017 | arrange-titlebar-button | Toggle arrange mode on | Arrange button shows accent tint and its active/checked state. |
| composable-tabs-window-controller-018 | settings-titlebar-button | Click the settings titlebar button | The settings view is presented as a sheet. |
| composable-tabs-window-controller-019 | arrange-menu-state | Arrange mode enabled for the window; validate the bound menu item | Menu item shows a checked state. |
| composable-tabs-window-controller-020 | search-routing | Search target is pane P; type `"foo"` | The search target receives the query `"foo"`. |
| composable-tabs-window-controller-021 | search-availability | Search target reports that it does not support search | Search field is disabled. |
| composable-tabs-window-controller-022 | search-target-clearing | Field contains `"foo"`; search target changes to a different searchable pane | Field text becomes `""`. |
| composable-tabs-window-controller-023 | status-footer-content | Project `"Zork"`, tab `"Main"`, pane title `"main.swift"`, no selection description | Footer reads `"Zork › Main › main.swift"`. |
| composable-tabs-window-controller-024 | help-drawer-toggle | Drawer closed; invoke the help action | Drawer opens; invoking again closes it. |
| composable-tabs-window-controller-025 | help-visibility-persistence | Open help, close window, reopen a window for the same project | Drawer reopens automatically. |
| composable-tabs-window-controller-026 | help-tab-width-persistence | Help never opened in this window; close the window | No drawer-tab/drawer-width setting is written. |
| composable-tabs-window-controller-027 | help-glyph-state | Open the help drawer | Help button icon is the filled question-mark glyph, tooltip "Hide Help", accessibility description still "Help". |
| composable-tabs-window-controller-028 | tab-activation-focus | Tab T's last focus was leaf L; activate T | Keyboard focus becomes L's view, after the tab's view hierarchy is mounted. |
| composable-tabs-window-controller-029 | pane-teardown-on-close | Window has a terminal pane with a running shell; close the window | The shell is terminated (every pane's teardown runs). |
| composable-tabs-window-controller-030 | divider-flush-on-close | Project has stored tabs; drag a divider, then close the window within 300ms | The dragged thickness is persisted before teardown. |
| composable-tabs-window-controller-031 | reload-persist-suppression | Trigger a tab-reload operation on a window with 3 tabs | No intermediate persist writes a partial tab set; exactly one persist reflects the final reloaded state. |
| composable-tabs-window-controller-032 | pane-enumeration-order | Two tabs, each split into two panes on the top and left edges | Enumerating every pane returns tab-1's panes (top before left, leaf order), then tab-2's, in the same order on repeated calls. |
| composable-tabs-window-controller-033 | scripting-tab-selection | Set the active tab to an existing group's id, enabled only on the bottom edge | That group's bottom-edge member becomes active. |
| composable-tabs-window-controller-034 | redundant-tab-selection-guard | Tab T is already active; select tab T again | No additional persist, focus-restore, or chrome refresh occurs. |
| composable-tabs-window-controller-035 | edge-set-assignment-order | Only the top edge enabled; assign the enabled-edge set to `["bottom"]` | The bottom edge becomes enabled before the top edge is disabled; final state is the bottom edge only. |
| composable-tabs-window-controller-041 | edges-follow-global-until-chosen | A project with no stored edge choice is open; change the app-wide tab positions from top to left | The window's enabled edges become the left edge alone, the left edge is topped up, and the stored edge choice stays absent. |
| composable-tabs-window-controller-042 | edge-choice-explicit-only | A project with no stored edge choice; enable the right edge through the window's edge setter, then change the app-wide tab positions | The right edge stays enabled, the window ignores the setting change, and the stored edge choice includes the right edge. |
| composable-tabs-window-controller-043 | shared-configuration-arrangement-only | Two project windows on different edges; the second adopts the first's configuration | The second window's panes take the first's shape and sizes; its enabled edges are unchanged. |
| composable-tabs-window-controller-036 | minimum-size | Inspect the window's configured geometry before the window is ever shown | The configured minimum size is 400×300pt, matching what the window itself enforces. |
| composable-tabs-window-controller-037 | status-footer-content | Project `"Zork"`, active tab's title is `""` (empty), pane title `"main.swift"`, no selection description | Footer reads `"Zork › main.swift"` — the empty tab title contributes no leading `" › "`. |
| composable-tabs-window-controller-038 | search-target | The active pane changes from pane A to pane B, triggering a recomputation of search availability | The search target becomes pane B, matching the field's newly computed enabled state/placeholder. |
| composable-tabs-window-controller-039 | confines-to-ui-thread | Use the component from a thread other than the UI thread | The use is rejected, at build time or by a runtime check; the component's state is unchanged |
| composable-tabs-window-controller-040 | extra-toolbar-items | A window with no shelf made with two targeted buttons `first`, `second` aimed at a receiver | Item order is `first`, `second`, flexible space, search, help; `first`'s button targets the receiver. |
| composable-tabs-window-controller-044 | use-global-tab-positions | A project whose stored edge choice is Top and Left, with the app-wide tab position Bottom; call `useGlobalTabPositions()` | The stored edge choice is cleared (loads as absent), the window shows the Bottom edge, and a later change of the app-wide position is followed |
| composable-tabs-window-controller-045 | tab-activation-focus | Tab T has two leaf panes, neither ever focused; the first holds a text view; activate T | Keyboard focus becomes the first pane's text view, not a split view or the pane container |

