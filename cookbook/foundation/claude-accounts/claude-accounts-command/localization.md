
The library writes hardcoded English strings and has no localization table. The user-facing strings below are the contract (the reference wording, byte for byte, with the program name substituted).

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| help text | `usage: <name> [command]` and one line per subcommand | `help`, usage errors |
| unknown option | `unknown option <arg>` | first argument starts with `-` |
| unknown name | `unknown command or account "<name>"` | launch of an unmatched name |
| no token | `No token given.` | `save` |
| not printed | `Not printed.` | declined `token` |
| nothing forgotten | `Nothing forgotten — give the full name to forget without asking.` | declined fragment `forget` |
| conflicting flags | `Pick one of --login and --token.` | `use`, `token`, `forget` |
| no choices | `No saved accounts to choose from.` | picker |
| no choice | `No account chosen.` | picker |
| write default | `Done.` | a write whose response has no message |
| not stored | the sentence of `inproc-token-unstored` | a start, `use` and `token` |
| not logged in | `Not logged in — no terminal token and no machine-wide login.` | `which` |
| in-process answers | the section 5 sentences | `ClaudeInProcessTransport` |
| marked, unmarked | `<account> is now marked for unattended use.`, `<account> is no longer marked for unattended use.` | `mark`, `unmark` |
| nothing to change | `<account> was already marked for unattended use.`, `<account> was not marked for unattended use.` | `mark`, `unmark` |
| not marked, start | the sentence of `start-marked-only` | a start without a terminal |
| not marked, switch | the sentence of `switch-marked-default` | `switch` without `--any` |
| not Anthropic's | `<name> will not start <resolved path>: it is not a claude signed by Anthropic.` | any start |
| no program | `Couldn't start claude: there is no claude on PATH.` | any start |

