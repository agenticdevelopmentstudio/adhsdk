
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| at-001 | unknown-name-fails | helper type, name `Nope` | launch fails with the definition's error |
| at-002 | own-database | helper `SampleHelper` under scratch home H | `H/Library/Group Containers/<group>/SampleHelper/SampleHelper.db` |
| at-003 | helper-no-status-item | helper launched | no status item |
| at-004 | standard-main-menu | helper launched | `menu.app.settings`, `menu.app.quit` present |
| at-005 | host-quits-helpers-before-update | host with helpers A (running) and B (not running); the updater announces an install | A asked to terminate by pid, B not asked, the relaunch waits for A to end |
| at-006 | host-quits-helpers-before-update | A ignores terminate | A reported still running after the wait; the install goes on |
