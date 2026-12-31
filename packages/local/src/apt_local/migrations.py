"""Apply a namespace's numbered migrations to a SQLite database.

Several tools can keep their tables in one file. Each takes a namespace, and
each namespace has a schema version of its own, kept in the ledger table
``apt_local_migrations`` in that file: one row for each migration applied.
``PRAGMA user_version`` is never read or written, so a tool that keeps its
version there is not disturbed.

A migration is a function that takes the connection. It runs inside a
transaction this module begins and commits, so it must not commit, roll back
or call ``executescript`` (which commits before it runs). Nothing else in the
package commits.

A migration's ledger row is written in that transaction before the migration
runs, with a random BLOB for ``applied_at`` until the migration has succeeded.
The row is how a commit is told apart from a rollback: SQLite's own rollback
of the whole transaction takes it away, and a migration's commit leaves it in
the file. Only rows whose ``applied_at`` is text are counted or listed.
"""
from __future__ import annotations

import sqlite3
import uuid
from dataclasses import dataclass
from typing import Callable, Iterable, List, Optional, Tuple

from apt_local.clock import utc_now

LEDGER_TABLE = "apt_local_migrations"

_CREATE_LEDGER = f"""
CREATE TABLE IF NOT EXISTS {LEDGER_TABLE} (
    namespace  TEXT    NOT NULL,
    version    INTEGER NOT NULL,
    applied_at TEXT    NOT NULL,
    PRIMARY KEY (namespace, version)
)
"""

_SAVEPOINT = "apt_local_migration"

# A row whose applied_at is not text is a migration still being applied.
_APPLIED = "typeof(applied_at) = 'text'"

Clock = Callable[[], str]


@dataclass(frozen=True)
class Migration:
    """One numbered step of a namespace's schema.

    ``apply`` receives the connection, inside an open transaction. It runs its
    statements one ``execute`` at a time and never ends the transaction.
    """

    number: int
    apply: Callable[[sqlite3.Connection], None]


class MigrationError(Exception):
    """A namespace's migrations could not be applied."""


class MigrationListError(MigrationError, ValueError):
    """The migrations given are not numbered 1, 2, 3 and so on."""


class SchemaTooNewError(MigrationError):
    """The database records a higher version than the migrations given reach."""

    def __init__(self, namespace: str, recorded: int, highest: int) -> None:
        super().__init__(
            f"namespace {namespace!r} is at schema version {recorded} in this database, "
            f"but the highest migration given is {highest}: "
            "the database was written by newer code"
        )
        self.namespace = namespace
        self.recorded = recorded
        self.highest = highest


class MigrationTransactionError(MigrationError):
    """A transaction was open that should not be, or closed that should be open."""


def schema_version(conn: sqlite3.Connection, namespace: str) -> int:
    """The number of the namespace's last applied migration, 0 when it has none.

    Reads only: a database with no ledger table gets none from this.
    """
    _require_namespace(namespace)
    if not _ledger_exists(conn):
        return 0
    row = conn.execute(
        f"SELECT MAX(version) FROM {LEDGER_TABLE} WHERE namespace = ? AND {_APPLIED}",
        (namespace,),
    ).fetchone()
    return int(row[0]) if row[0] is not None else 0


def migration_history(conn: sqlite3.Connection, namespace: str) -> List[Tuple[int, str]]:
    """Each migration applied for the namespace: its number and when, lowest first."""
    _require_namespace(namespace)
    if not _ledger_exists(conn):
        return []
    rows = conn.execute(
        f"SELECT version, applied_at FROM {LEDGER_TABLE} "
        f"WHERE namespace = ? AND {_APPLIED} ORDER BY version",
        (namespace,),
    ).fetchall()
    return [(int(row[0]), str(row[1])) for row in rows]


def apply_migrations(
    conn: sqlite3.Connection,
    namespace: str,
    migrations: Iterable[Migration],
    *,
    clock: Optional[Clock] = None,
) -> List[int]:
    """Apply the namespace's migrations not yet applied; return their numbers.

    Each migration runs in its own transaction with its ledger row, and that
    transaction is committed here. When one raises, what of it is uncommitted
    is rolled back, later ones do not run, earlier ones stay, and its own
    exception reaches the caller when nothing of it was committed. When it had
    committed first, what reaches the caller is ``MigrationTransactionError``,
    raised from its exception (an exception that is not an ``Exception``, such
    as ``KeyboardInterrupt``, reaches the caller as itself). ``clock`` gives
    the time recorded for each migration (``utc_now`` when none is given).

    Raises ``MigrationListError`` for a list with a gap, a repeat or a first
    number other than 1, ``SchemaTooNewError`` when the database is ahead of
    the list, and ``MigrationTransactionError`` when the connection already
    has a transaction open or a migration ended the one it was given.
    """
    _require_namespace(namespace)
    ordered = _ordered(migrations)
    highest = len(ordered)
    if conn.in_transaction:
        # Committing a migration would commit the caller's pending work too.
        raise MigrationTransactionError(
            "apply_migrations needs a connection with no transaction open: "
            "commit or roll back first"
        )
    read_time = clock if clock is not None else utc_now

    # Read without a lock first, so a database that is up to date (every open
    # after the first) never takes the write lock.
    recorded = schema_version(conn, namespace)
    if recorded > highest:
        raise SchemaTooNewError(namespace, recorded, highest)

    applied: List[int] = []
    for migration in ordered[recorded:]:
        if _apply_one(conn, namespace, migration, highest, read_time):
            applied.append(migration.number)
    return applied


def _apply_one(
    conn: sqlite3.Connection,
    namespace: str,
    migration: Migration,
    highest: int,
    read_time: Clock,
) -> bool:
    """Apply one migration in one transaction; False when it was already applied."""
    number = migration.number
    marker = uuid.uuid4().bytes
    # An explicit BEGIN, because the sqlite3 module opens a transaction by
    # itself only before INSERT, UPDATE, DELETE and REPLACE: without this a
    # migration's CREATE or ALTER would commit at once and survive a failure.
    # IMMEDIATE takes the write lock before the version is read again, so two
    # processes migrating the same file cannot both apply the same number.
    conn.execute("BEGIN IMMEDIATE")
    try:
        recorded = schema_version(conn, namespace)
        if recorded > highest:
            raise SchemaTooNewError(namespace, recorded, highest)
        if recorded >= number:
            # Another connection applied it between the first read and the lock.
            conn.execute("ROLLBACK")
            return False
        conn.execute(_CREATE_LEDGER)
        # A row left by a cleanup that failed would collide with this one.
        conn.execute(
            f"DELETE FROM {LEDGER_TABLE} WHERE namespace = ? AND version = ? AND NOT {_APPLIED}",
            (namespace, number),
        )
        conn.execute(
            f"INSERT INTO {LEDGER_TABLE} (namespace, version, applied_at) VALUES (?, ?, ?)",
            (namespace, number, marker),
        )
        conn.execute(f"SAVEPOINT {_SAVEPOINT}")
    except BaseException:
        _roll_back(conn)
        raise

    try:
        migration.apply(conn)
    except BaseException as err:
        _after_raise(conn, namespace, number, marker, err)
        raise

    try:
        conn.execute(f"RELEASE {_SAVEPOINT}")
    except sqlite3.OperationalError as err:
        # The savepoint is gone when the migration committed or rolled back,
        # whatever it did afterwards.
        try:
            committed = _clean_up(conn, namespace, number, marker)
        except Exception as cleanup_err:
            raise _transaction_ended(namespace, number, None, cleanup_err) from err
        raise _transaction_ended(namespace, number, committed) from err

    try:
        applied_at = read_time()
        if not isinstance(applied_at, str) or not applied_at:
            raise TypeError(
                f"the clock must return a non-empty string, not {applied_at!r}"
            )
        conn.execute(
            f"UPDATE {LEDGER_TABLE} SET applied_at = ? WHERE namespace = ? AND version = ?",
            (applied_at, namespace, number),
        )
        conn.execute("COMMIT")
    except BaseException:
        _roll_back(conn)
        raise
    return True


def _after_raise(
    conn: sqlite3.Connection,
    namespace: str,
    number: int,
    marker: bytes,
    err: BaseException,
) -> None:
    """Clean up after a migration that raised; raise what replaces its error.

    Returns, so the caller re-raises the migration's own error, when nothing
    of the migration was committed, and for an error that is not an
    ``Exception`` (``KeyboardInterrupt``, ``SystemExit``) whatever happened.
    """
    try:
        committed = _clean_up(conn, namespace, number, marker)
    except Exception as cleanup_err:
        if isinstance(err, Exception):
            raise _transaction_ended(namespace, number, None, cleanup_err) from err
        return
    if committed and isinstance(err, Exception):
        raise _transaction_ended(namespace, number, True) from err


def _clean_up(conn: sqlite3.Connection, namespace: str, number: int, marker: bytes) -> bool:
    """Roll back what is open and delete the migration's ledger row if it is
    in the file; True when it was, which means the migration committed."""
    _roll_back(conn)
    if not _ledger_exists(conn):
        return False
    key = (namespace, number, marker)
    where = "namespace = ? AND version = ? AND applied_at = ?"
    if conn.execute(f"SELECT 1 FROM {LEDGER_TABLE} WHERE {where}", key).fetchone() is None:
        return False
    conn.execute("BEGIN IMMEDIATE")
    try:
        conn.execute(f"DELETE FROM {LEDGER_TABLE} WHERE {where}", key)
        conn.execute("COMMIT")
    except BaseException:
        _roll_back(conn)
        raise
    return True


def _roll_back(conn: sqlite3.Connection) -> None:
    if conn.in_transaction:
        conn.execute("ROLLBACK")


def _transaction_ended(
    namespace: str,
    number: int,
    committed: Optional[bool],
    cleanup_err: Optional[BaseException] = None,
) -> MigrationTransactionError:
    """The error for a migration that ended the transaction it ran in.

    ``committed`` is None when the cleanup after it failed (``cleanup_err``).
    """
    text = (
        f"migration {number} of namespace {namespace!r} ended the transaction it ran in "
        "(a commit, a rollback or executescript); it is not recorded as applied"
    )
    if committed is None:
        text = (
            f"migration {number} of namespace {namespace!r} failed, and cleaning up after it "
            f"failed too ({cleanup_err!r}); what it committed may still be in the database, "
            "with a ledger row that is not counted as applied"
        )
    elif committed:
        text += ", and what it committed may still be in the database"
    return MigrationTransactionError(text)


def _ordered(migrations: Iterable[Migration]) -> List[Migration]:
    """The migrations by number, refused unless they are 1, 2, 3 and so on."""
    given = list(migrations)
    for migration in given:
        # bool is an int to Python, and True would pass for 1.
        if not isinstance(migration.number, int) or isinstance(migration.number, bool):
            raise MigrationListError(
                f"a migration's number must be an integer, not {migration.number!r}"
            )
    ordered = sorted(given, key=lambda migration: migration.number)
    numbers = [migration.number for migration in ordered]
    expected = list(range(1, len(ordered) + 1))
    if numbers != expected:
        raise MigrationListError(
            f"migrations must be numbered 1, 2, 3 and so on with no gap and no repeat; got {numbers}"
        )
    return ordered


def _require_namespace(namespace: str) -> None:
    if not isinstance(namespace, str) or not namespace:
        raise ValueError(f"a namespace must be a non-empty string, not {namespace!r}")


def _ledger_exists(conn: sqlite3.Connection) -> bool:
    row = conn.execute(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", (LEDGER_TABLE,)
    ).fetchone()
    return row is not None
