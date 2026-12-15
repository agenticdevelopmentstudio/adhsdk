
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| area-001 | area-test-home | `APP_TEST_HOME=/s`, group `G` | `/s/Library/Group Containers/G/` |
| area-002 | area-real-home | `APP_TEST_HOME` unset, real home `/Users/u` | `/Users/u/Library/Group Containers/G/` |
| area-003 | area-real-home | `APP_TEST_HOME=""` | the real home's path |
| area-004 | app-database | app `ADEmail` | `<area>/ADEmail/ADEmail.db` |
| area-005 | apps-share-area | apps `Host`, `Helper` | same area; `<area>/Host/`, `<area>/Helper/` |
| area-006 | area-sandbox-independent | sandboxed and unsandboxed definitions, group `G` | identical paths |
