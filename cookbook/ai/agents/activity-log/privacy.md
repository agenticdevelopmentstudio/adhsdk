
- **Data collected**: each entry stores `argumentsJSON` verbatim (which may contain user content such as notice text), the `reason`, the `summary` and the inverse's arguments.
- **Storage**: the table `agent_activity` in the host's database (roosterd: `events.sqlite`), unencrypted by the log.
- **Transmission**: the log itself transmits nothing; entries leave the process only through the `GET activity` route and `agent.event` push, specified elsewhere.
- **Retention**: until `prune` deletes them; see the open question on `log-prune-schedule`.

