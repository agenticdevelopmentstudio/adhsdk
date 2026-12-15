
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| am-001 | one-item-per-installed-helper | bundle holds SampleHelper | items [SampleHelper, —, Quit All Applications] |
| am-002 | item-identifier | `SampleHelper` | `menu.applications.samplehelper` |
| am-003 | item-identifier | `ADCode` | `menu.applications.adcode` |
| am-004 | quit-all-item | — | `menu.applications.quit-all-applications` |
| am-005 | no-helpers | empty `Contents/Helpers/` | [Quit All Applications], disabled |
