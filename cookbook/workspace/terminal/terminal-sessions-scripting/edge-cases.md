
- A pane on a tab never shown has no shell and lists no session until it loads.
- A session id may be given in any case and with surrounding whitespace.
- `send text` with no `to` skips a private session even when it is the one shown.
- `send text … to session s`, where `s` holds a session, and `to session (id of s)` reach the command as unevaluated references; each names that session, and one that names no session fails with `-1728`, never typing into the session shown.
