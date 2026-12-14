| ID | Requirements | Input | Expected |
|----|--------------|-------|----------|
| settings-scripting-001 | catalog-from-panels | `name of every setting` | Every key the panels show, privacy ones absent. |
| settings-scripting-002 | write-through-store | `set value of setting "terminal_font_size" to 15` | The Terminal panel shows 15; reading it back answers 15. |
| settings-scripting-003 | plain-values | Set an enum setting to a value not in its `choices` | Fails naming the setting and its values. |
| settings-scripting-004 | privacy-refused-by-name | `value of setting "browser.agent_privacy.enabled"` | `-1708`-class refusal (`NSOperationNotSupportedForKeyScriptError`) naming the setting. |
| settings-scripting-005 | settings-visible | `set settings visible to true`, then false | The window opens without activating the app, then closes. |
| settings-scripting-006 | theme-make-duplicate | `make new theme with properties {name:"T"}` | A custom theme T appears in the Theme panel. |
| settings-scripting-007 | theme-locks | `delete theme "Dracula"` | Fails; the theme stays. |
| settings-scripting-008 | current-theme | `set current theme to theme "T"` | The app recolors with T; `name of current theme` is "T". |
| settings-scripting-009 | test-home-defaults | Any write under `APP_TEST_HOME` | The owner's defaults domain is unchanged. |
| settings-scripting-010 | json-values | `value of setting "key_commands.bindings"`, then set it back to that text | JSON text; setting it back leaves the Key Commands panel unchanged. |
| settings-scripting-011 | panel-names-unread-settings | `exists setting "stenographer_summaries_model"` with no provider selected | true, and its value reads and sets. |
