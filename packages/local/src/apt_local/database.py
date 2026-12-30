"""Open a SQLite database at a path the caller gives.

The path always comes from the caller: nothing here reads a setting, an
environment variable or a home directory. Neither function sets a pragma, so
a file shared with another tool keeps the journal mode and the foreign-key
enforcement that tool expects.
"""
from __future__ import annotations

import sqlite3
from pathlib import Path
from typing import Optional, Union

# Seconds a connection waits for another connection's lock before failing.
# The sqlite3 module's own default is 5, which fails a short reader that
# opens while a long writer holds the lock.
DEFAULT_TIMEOUT = 60.0

PathLike = Union[str, Path]


def open_database(path: PathLike, *, timeout: float = DEFAULT_TIMEOUT) -> sqlite3.Connection:
    """Open the database at ``path`` for reading and writing.

    Creates the file and its missing parent directories. An existing
    database is left as it is: no table, no row and no pragma changes. Rows
    are ``sqlite3.Row``, read by column name. Raises ``sqlite3.DatabaseError``
    when what is at the path is not a SQLite database.
    """
    file = Path(path)
    file.parent.mkdir(parents=True, exist_ok=True)
    return _checked(sqlite3.connect(str(file), timeout=timeout))


def open_database_readonly(
    path: PathLike, *, timeout: float = DEFAULT_TIMEOUT
) -> Optional[sqlite3.Connection]:
    """Open the database at ``path`` so that no statement can write to it.

    Returns ``None`` when nothing is at the path, and creates nothing. Rows
    are ``sqlite3.Row``. Raises ``sqlite3.DatabaseError`` when what is at the
    path is not a SQLite database.
    """
    file = Path(path)
    if not file.exists():
        return None
    # as_uri percent-encodes the path, so a space, `?`, `#` or `%` in a name
    # is never read as part of the URI's query.
    uri = file.resolve().as_uri() + "?mode=ro"
    return _checked(sqlite3.connect(uri, uri=True, timeout=timeout))


def _checked(conn: sqlite3.Connection) -> sqlite3.Connection:
    """Give the connection its row type and make sure it holds a database.

    sqlite3.connect opens the file lazily, so a path that holds something
    else would otherwise fail at the caller's first query, far from the open.
    The read below changes nothing and starts no transaction.
    """
    conn.row_factory = sqlite3.Row
    try:
        conn.execute("SELECT 1 FROM sqlite_master LIMIT 1").fetchone()
    except sqlite3.DatabaseError:
        conn.close()
        raise
    return conn
