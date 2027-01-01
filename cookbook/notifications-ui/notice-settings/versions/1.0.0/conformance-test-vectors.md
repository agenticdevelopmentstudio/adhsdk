
The tests live in `NoticeSettingsBackingTests` under the NotificationsUI tests. The recipe is written before the code; each vector names the case it covers.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| notice-settings-001 | notice-settings-keys | Read `NoticeSettings.keys` | It holds `notice_routing_rules` and `notice_toast_stack_offsets` and nothing else. |
| notice-settings-002 | install-routes-keys, install-other-keys-untouched | Install over an in-memory backend; set `routingRules` and an unrelated key | The rules reach the backend, not the fallback; the unrelated key reaches the fallback only. |
| notice-settings-003 | install-keeps-readers | Install over a backend holding rules; start; change the rules in the backend | `NoticeSettings.routingRules` reads the backend's rules and an observer of it fires. |
| notice-settings-004 | install-before-load | Install over a backend whose load fails | `routingRules` reads the fallback's stored value. |
| notice-settings-005 | no-install-unchanged | No install; set `routingRules` | The value is in the plain provider under `notice_routing_rules`, as before. |
| notice-settings-006 | stack-offset-headless | Encode `NoticeStackOffset(dx: 3, dy: -4)` | `{"dx":3,"dy":-4}`, decoded back equal. |
| notice-settings-007 | install-seeds-backend | Local custom rules and offsets; install over an empty backend and start | Both read the local values and both are stored in the backend. |
| notice-settings-008 | install-seeds-backend | Local rules, backend rules; start, remove the rules, start again | The backend's rules are read; after the remove nothing is reseeded and the defaults are read. |
