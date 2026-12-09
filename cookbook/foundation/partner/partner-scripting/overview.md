The Coding Partner's part of the shared scripting dictionary. A script reads
the application's `partner` (whether it is `enabled`, its `state` and its
`queued count`), sets `enabled` to start or stop it, and sends it `show
partner`, `restart partner`, `new partner session`, `clear partner transcript`
and `purge done`. It reads the partner's `attention item`s and presses their
buttons with `begin discussion`, `resolve` and `confirm`, or follows them with
`show session` and `open reference`; reads its `code review`s and shows one
with `show review`; and makes, changes, deletes and runs its `job`s. What the
partner may do unasked (its permission mode and allowed tools) is named in the
dictionary only so a script that asks is refused by name. None of it brings
the app forward, and nothing a script does starts claude except what the
toolbar's own Start and Restart would.
