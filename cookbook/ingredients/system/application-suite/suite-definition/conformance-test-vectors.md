
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| def-001 | host-id-is-suite-id | suite `com.agenticdevelopmentstudio.adkitchen` | host id `com.agenticdevelopmentstudio.adkitchen` |
| def-002 | member-id-scheme | helper `ADEmail` | `com.agenticdevelopmentstudio.adkitchen.ademail` |
| def-003 | member-id-scheme | helper `ADWeb` | `com.agenticdevelopmentstudio.adkitchen.adweb` |
| def-004 | member-id-scheme | daemon `adhd` | `com.agenticdevelopmentstudio.adkitchen.adhd` |
| def-005 | validate-helpers | helper ADEmail with id `com.agenticdevelopmentstudio.ademail` | fails naming ADEmail |
| def-006 | validate-exact-match | helper ADEmail with id `com.agenticdevelopmentstudio.adkitchen.ADEmail` | fails naming ADEmail |
| def-007 | validate-helpers | helpers ADWeb (right), ADEmail (wrong) | fails naming ADEmail, not ADWeb |
| def-008 | validate-passes, daemon-optional | no daemon, every id by the scheme | valid |
| def-009 | validate-daemon | daemon `adhd` with id `com.example.adhd` | fails naming adhd |
