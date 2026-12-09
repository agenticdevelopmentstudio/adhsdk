| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| partner-scripting-001 | permissions-refused | `get permission mode of partner` | Error `unsupported`, naming the permission mode. |
| partner-scripting-002 | partner-enabled | `set enabled of partner to true` under a test home | The setting is on; `state` reads `Failed: …` (no automation endpoint), and no claude process starts. |
| partner-scripting-003 | jobs, schedule | `make new job with properties {name:"j", schedule:30}` | Fails; no job is added. |
| partner-scripting-004 | jobs | `delete` a built-in job | Error `unsupported`; the job remains. |
| partner-scripting-005 | purge-done | `purge done` with two done items and one open | Answers 2; the open item remains. |
| partner-scripting-006 | attention-buttons | `resolve` a notification | Fails: its button is confirm. |
| partner-scripting-007 | run-job | `run job` a disabled job | Fails naming that it is disabled. |
