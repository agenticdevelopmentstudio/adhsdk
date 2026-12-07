
The tests live in `NoticeDisplayOverrideTests` under the Notifications tests. The recipe is written before the code.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| rules-override-001 | override-encoding | Encode `.style(.now)`, `.hide`, `.items(set)` | `"now"`, `"hide"`, `{"items":{…}}`. |
| rules-override-002 | override-decoding | Decode `{"style":"soon"}` | `.style(.soon)`. |
| rules-override-003 | override-lenient | A notice JSON with `"displayOverride": 42` | Decodes; `displayOverride` is nil. |
| rules-override-004 | override-wins | A rule override sends source `ci` to `hide`; the notice from `ci` has `displayOverride` `.style(.emergency)` | The emergency set. |
| rules-override-005 | override-wins | `.items(set)` | Exactly `set`. |
| rules-override-006 | override-wins | `.hide` on a `now` notice | The `now` set with no items. |
| rules-override-007 | override-absent | No override, no rules | The urgency's set. |
