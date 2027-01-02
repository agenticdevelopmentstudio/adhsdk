
Every vector uses the names `Acme`, `acmed` and `com.example.acmed` unless it says otherwise.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| host-names-001 | one-host-value | build the value from outside the module | the three names read back as given |
| host-names-002 | explanation-names-daemon | the note for an unknown row | contains `acmed` |
| host-names-003 | explanation-names-daemon | the note for an off-but-running row | contains `acmed` |
| host-names-004 | explanation-names-daemon | the notes for off, on, and on-but-blocked rows | no note, or a note with neither name |
| host-names-005 | granted-and-unavailable-name-daemon | advice for granted and for unavailable | contains `acmed` |
| host-names-006 | refused-names-app-entry | advice for denied and for undetermined | contains `switch on Acme` and `covers acmed` |
| host-names-007 | never-send-to-daemon-entry | advice for every result and permission | never `switch on acmed` or `find acmed` |
| host-names-008 | not-needed-names-nobody | advice for a permission not needed | contains neither name |
| host-names-009 | explanation-names-daemon, refused-names-app-entry | a second pair, `Globex` and `globexd` | the texts hold the second pair and not the first |
| host-names-010 | stderr-line-starts-with-daemon | a store operation fails while the collector runs | standard error gets a line starting `acmed: ` that names the operation |
| host-names-011 | stderr-line-starts-with-daemon | the migration at start fails | standard error gets `acmed: runMigrations failed: ...`, and start answers false |
| host-names-012 | log-under-host-subsystem | a store operation fails while the collector runs | the system log holds the entry under the given subsystem |

