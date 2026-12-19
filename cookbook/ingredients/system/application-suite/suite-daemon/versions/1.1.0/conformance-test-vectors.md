| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| sd-001 | state-mapping | bundle lacks the daemon, SMAppService `.enabled` | not found in the bundle, no register call |
| sd-002 | state-mapping | `.enabled`, daemon answers pid 42 | running, pid 42 |
| sd-003 | state-mapping | `.enabled`, no answer | registered and not running |
| sd-004 | state-mapping | `.requiresApproval` | needs approval |
| sd-005 | state-mapping | `.notFound`, bundle present | not registered |
| sd-006 | test-home-no-registration | `APP_TEST_HOME` set; launch, run mode change, Restart | zero register and unregister calls |
| sd-007 | not-running-error | call with nothing registered | `notRunning` error in under 5 s |
| sd-008 | while-apps-run | last attached connection goes, mode while-apps-run | exit after the idle delay (10 s) |
| sd-009 | at-login | last attached connection goes, mode at-login | no exit |
| sd-010 | prompt-approval | connection lost, `.requiresApproval` | one alert, no register |
| sd-011 | missing-no-loop | bundle lacks the daemon, connection lost repeatedly | one report, zero start attempts |
| sd-012 | no-daemon-nothing | definition without daemon | no panel, no status/register call, no connection |
| sd-013 | service-endpoints | listener publishes `adhd`; client asks for `adhd`, then `nope` | the endpoint; `serviceUnavailable`; attached count 0 |
| sd-014 | cli-probe | published `requiresApproval` with no answer / daemon answers (whatever was published, `requiresApproval` included) / published `enabled` with no answer / nothing published / no daemon declared | needs approval / running / registered not running / not registered / not found; no register call |
| sd-015 | test-home-no-connection | `APP_TEST_HOME`, opt-in off | no register, no connection made |
| sd-016 | test-home-no-connection | `APP_TEST_HOME`, opt-in on, nothing answers | connection attempted, no register, state not running |
| sd-017 | suite-default-run-mode | nothing stored, definition default `at-login` | controller reports `at-login` |
