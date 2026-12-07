
| State | What shows |
|-------|------------|
| Template resolves | The Name row, one row per template field, and the "Default Model" row. |
| Template does not resolve | The Name row only: no field rows and no "Default Model" row; the title falls back to the configuration's name. |
| Stored model empty | The "Default Model" row names the template's resolved default model. |
| No model to show | The "Default Model" row reads "Choose a Model". |
| Secret stored | The secret field shows dots, per the secure text row. |
| Nothing selected | The − button is disabled. |
| Plugins failed to load | A load-failures row follows the configurations. |
| Registry options absent | The panel is the plain Connections panel; no Roles row, dots, caption, Thinking or Connection group. |
| Registry options present | The sidebar is headed "Models", the first row is Roles, and each editor carries the caption, Thinking, Connection and Roles rows. |
| Roles assigned | The Roles row's subtitle lists the display names of the held roles, such as "Default · Fast". |
| No role assigned | The Roles row's subtitle reads "none assigned". |
| Role unassigned and unused | The Roles page row reads "Not assigned. Nothing uses it yet." in place of its summary, and its popup shows "None". |
| Role held outside the catalog | A Roles page row for that role, named by its raw id, follows the catalog roles. |
| Probing | The model row's dot is hollow grey. |
| Reachable | The dot is filled. |
| Unreachable | The dot is hollow and the reason follows it, such as "LM Studio · not running". |
| Entry disabled | The row has no dot and is not probed; the Roles page popups omit it. |
| Used by other apps | The caption ends with " · used by: " and their names. |
| Used by no app | The caption ends after "on this Mac". |
| Extended thinking on | The switch is on and the budget field shows the stored tokens and is enabled. |
| Extended thinking off | The switch is off and the budget field is disabled. |
| Budget out of range | The field returns to the stored value, the panel shows refusal feedback and nothing is written. |
| Never tested | The Status row reads "Not tested". |
| Testing | The Status row reads "Testing…" and the Test button is disabled. |
| Test passed | The Status row reads "✓ reachable · 412 ms · tools ✓ · thinking ✓" (an unknown flag is left out). |
| Test failed | The Status row reads "✗ " and the message, such as "✗ 401 invalid x-api-key". |
| Entry holds no role | The editor's Roles row reads "None". |
| Registry empty | The area beside the list shows "No models yet", the host's message and an "Add Model…" button; the Roles row reads "none assigned". |
