
- **Python**: `sqlite3`, `pathlib`, `datetime`, `dataclasses`, `typing` and `uuid` from the standard library, with `from __future__ import annotations`, and nothing else. Written for Python 3.9: no `match`, no `X | Y` in an annotation that is evaluated, no parenthesised `with` items. The read-only open is `sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)`; `as_uri` does the percent-encoding.
- **Swift**: the same per-store ledger exists for the Apple stores as `SchemaHistory` (`packages/apple/AgenticDeveloperHubSDK/Database/SchemaHistory.swift`), one table per store; here it is one table with a `namespace` column.

<!-- No `## Reference Implementations` section is authored. Record the code that implements this
ingredient with `cookbook-project ingredients implements <uuid|rdid> <location> --platform <p>` and
`cookbook-project ingredients confirm <uuid|rdid>`;
a compiled doc or skill shows those rows as a derived section here. -->
