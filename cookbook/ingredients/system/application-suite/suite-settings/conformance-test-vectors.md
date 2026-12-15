
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| set-001 | scope-by-key-set | `theme.active_theme_id` | shared |
| set-002 | suite-key-set | `appearance_mode` | shared |
| set-003 | scope-by-key-set | `aiplugin.config.X.model` | shared |
| set-004 | scope-by-key-set | `editor.font_size` | per-app |
| set-005 | shared-store | A writes theme `dark`; B reads | `dark` |
| set-006 | per-app-store | A writes `editor.font_size` 14; B reads | default |
| set-007 | secure-shared-keychain | A writes secure shared key | Keychain item in group `<team>.com.agenticdevelopmentstudio.shared` |
| set-008 | cross-process-latency | host sets theme id; helper observes | new value within 2 s |
| set-009 | test-home-preferences | write under scratch home | real suite unchanged |
