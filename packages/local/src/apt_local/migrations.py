"""Apply a namespace's numbered migrations to a SQLite database.

Several tools can keep their tables in one file. Each takes a namespace, and
each namespace has a schema version of its own, kept in the ledger table
``apt_local_migrations`` in that file: one row for each migration applied.
``PRAGMA user_version`` is never read or written, so a tool that keeps its
version there is not disturbed.

A migration is a function that takes the connection. It runs inside a
transaction this module begins and commits, so it must not commit, roll back,
release the helper's savepoint or call ``executescript`` (which commits before
it runs). Nothing else in the package commits.

The helper does not try to tell whether a migration committed. A migration
that raises reaches the caller as its own exception, whatever it did first.
One that returns after removing the helper's savepoint makes the helper's
release of it fail, and that is reported as what it is: the release failed,
this attempt recorded nothing, and anything already committed is not undone.
One that removes it and then opens a savepoint of the same name again is not
detected: the release then succeeds, and what follows is undefined (the
recipe's migration-must-not-commit rule).

Whatever fails once a migration's transaction is begun, with any exception,
the helper runs ``ROLLBACK`` while a transaction is still open before the
exception goes on, so no transaction is left open and the file's write lock is
not held. Only a rollback that fails itself can leave one open. When the
original exception is an ``Exception``, the error then says so: a
``MigrationTransactionError`` that reaches the caller with a transaction open
says it may still be open, and one that reaches the caller with none open
never says so. When it is not (``KeyboardInterrupt``, ``SystemExit``), it
reaches the caller as itself, the rollback's failure as its context, and the
transaction may still be open (``conn.in_transaction`` says); so may it be
when the rollback itself raises something that is not an ``Exception``, which
reaches the caller as itself, the original as its context. One that says it
may still be open says nothing of what was or was not recorded (the failure
may be the helper's own ``COMMIT``, after its ledger row was written):
whatever the transaction holds, the migration's work and that row if the
helper had written it, is still in it, uncommitted, and the caller must roll it back or commit it. Under a caller's ``PRAGMA journal_mode=OFF``
SQLite's rollback is undefined, so what a failed migration wrote may stay in
the file; the helper promises nothing about it.

Besides a migration's own statements, applying it runs ``BEGIN IMMEDIATE``, a
savepoint and its release, ``COMMIT`` or ``ROLLBACK``, a ``SELECT`` on
``sqlite_master``, and ``CREATE TABLE IF NOT EXISTS``, ``INSERT`` and
``SELECT`` on the ledger ``apt_local_migrations``; an authorizer of the
caller's must allow them. Denying any of them but ``ROLLBACK`` fails the
migration, rolled back with nothing recorded unless ``ROLLBACK`` is denied too.
Denying ``ROLLBACK`` matters only when something fails: a migration that
succeeds is applied, and one that fails may then leave its transaction open,
as said above.
"""
from __future__ import annotations

import sqlite3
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

# What a MigrationTransactionError says when, and only when, the transaction
# it leaves is still open.
_MAY_STILL_BE_OPEN = "so its transaction may still be open"

# What such an error says instead of what was or was not recorded: the
# helper's own COMMIT can fail after its ledger row is written.
_STILL_HOLDS = (
    "whatever it holds (the migration's work, and its ledger row if the helper had "
    "written it) is still in it, uncommitted, and the caller must roll it back or commit it"
)

# What the release error says of this attempt, true only with no transaction open.
_RELEASE_OUTCOME = (
    "this attempt recorded nothing for it, the helper runs ROLLBACK when a transaction is "
    "still open, and anything already committed is not undone"
)

Clock = Callable[[], str]


@dataclass(frozen=True)
class Migration:
    """One numbered step of a namespace's schema.

    ``apply`` receives the connection, inside an open transaction. It runs its
    statements one ``execute`` at a time, never ends the transaction and never
    releases the helper's savepoint.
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
    if not _table_exists(conn, LEDGER_TABLE):
        return 0
    row = conn.execute(
        f"SELECT MAX(version) FROM {LEDGER_TABLE} WHERE namespace = ?",
        (namespace,),
    ).fetchone()
    return int(row[0]) if row[0] is not None else 0


def migration_history(conn: sqlite3.Connection, namespace: str) -> List[Tuple[int, str]]:
    """Each migration applied for the namespace: its number and when, lowest first."""
    _require_namespace(namespace)
    if not _table_exists(conn, LEDGER_TABLE):
        return []
    rows = conn.execute(
        f"SELECT version, applied_at FROM {LEDGER_TABLE} "
        "WHERE namespace = ? ORDER BY version",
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
    transaction is committed here. When one raises, ``ROLLBACK`` is run while
    a transaction is still open, this attempt records nothing for it, later
    ones do not run, earlier ones stay, and its own exception reaches the
    caller as itself, unchained, whatever the migration did first. The helper
    does not try to tell whether a migration committed, and what one
    committed is not undone. A call made with a transaction already open is
    refused, and that transaction is left as it was. Whatever fails once this
    has begun a migration's transaction, and with any exception, no
    transaction is left open when this raises: ``ROLLBACK`` is run first.
    Only a rollback that fails itself can leave one open, and what reaches
    the caller then is, for an ``Exception``, ``MigrationTransactionError``
    saying the rollback failed and the transaction may still be open, raised
    from the original; for one that is already a
    ``MigrationTransactionError``, one with its text, less its saying this
    attempt recorded nothing, that adds the transaction may still be open,
    with its cause and the original as its context; for one that is not
    an ``Exception``, the original itself, the rollback's failure as its
    context, and no error then says the transaction may still be open,
    though it may be. A rollback that itself raises something that is not an
    ``Exception`` lets that reach the caller as itself, the original as its
    context, and the transaction may then still be open too. A
    ``MigrationTransactionError`` saying it may still be open says nothing of
    what was or was not recorded: it says that whatever the transaction
    holds (the migration's work, and its ledger row if the helper had written
    it) is still in it, uncommitted, and that the caller must roll it back or
    commit it. A
    ``MigrationTransactionError`` that reaches the caller with no transaction
    open never says one may be.
    Besides each migration's own statements, this runs ``BEGIN IMMEDIATE``, a
    savepoint and its release, ``COMMIT`` or ``ROLLBACK``, a ``SELECT`` on
    ``sqlite_master``, and ``CREATE TABLE IF NOT EXISTS``, ``INSERT`` and
    ``SELECT`` on the ledger ``apt_local_migrations``, so an authorizer of the
    caller's must allow them. Denying ``BEGIN IMMEDIATE``, the savepoint or
    its release, the ledger's ``CREATE``, ``INSERT`` or ``SELECT``, the
    ``SELECT`` on ``sqlite_master`` or ``COMMIT`` fails the migration like any
    other failure, rolled back with nothing recorded unless ``ROLLBACK`` is
    denied too. Denying ``ROLLBACK`` matters only when something fails: a
    migration that succeeds is applied, and when one fails its transaction may
    still be open, as said above. ``clock`` gives the time recorded for each
    migration (``utc_now`` when none is given).

    Raises ``MigrationListError`` for a list with a gap, a repeat or a first
    number other than 1, ``SchemaTooNewError`` when the database is ahead of
    the list, and ``MigrationTransactionError`` when the connection already
    has a transaction open, and when a migration returned and the helper's
    release of its savepoint then failed with an ``Exception`` (with the
    release's error as its cause; the message says only that the release
    failed, that this attempt recorded nothing and that anything already
    committed is not undone, and makes no claim about whether the migration
    committed). An exception from the release that is not an ``Exception``
    (``KeyboardInterrupt``, ``SystemExit``) reaches the caller as itself,
    after the rollback.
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
    """Apply one migration in one transaction; False when it was already applied.

    Whatever escapes the attempt (any exception, from the migration, the
    helper's release, the clock, the ledger row or the commit), ``ROLLBACK``
    is run here while a transaction is still open before it goes on, so no
    transaction is left open; when it succeeds, the exception goes on as
    itself, unchained. A rollback that raises something that is not an
    ``Exception`` (``KeyboardInterrupt``, ``SystemExit``) is never caught
    here: it goes on as itself, the original as its context. When that
    rollback fails with an ``Exception`` and the transaction is
    still open, the original is never hidden and the error says the
    transaction may still be open, and what it holds, never what was or was
    not recorded: an
    ``Exception`` reaches the caller as ``MigrationTransactionError`` raised
    from it, one that already is a ``MigrationTransactionError`` as one with
    its text and that clause added (its cause kept, the original as its
    context), and any other exception goes on as itself, the rollback's
    failure as its context. This is the last thing every exception passes,
    so the clause is added here and nowhere else: with no transaction open,
    an exception goes on as itself and never says one may be.
    """
    # An explicit BEGIN, because the sqlite3 module opens a transaction by
    # itself only before INSERT, UPDATE, DELETE and REPLACE: without this a
    # migration's CREATE or ALTER would commit at once and survive a failure.
    # IMMEDIATE takes the write lock before the version is read again, so two
    # processes migrating the same file cannot both apply the same number.
    conn.execute("BEGIN IMMEDIATE")
    try:
        return _attempt(conn, namespace, migration, highest, read_time)
    except BaseException as err:
        if not conn.in_transaction:
            raise
        try:
            conn.execute("ROLLBACK")
        except Exception as rollback_err:
            # Only a transaction still open is reported as open: a rollback
            # that failed and yet closed it lets the exception go on as itself.
            if not conn.in_transaction or not isinstance(err, Exception):
                raise err
            if not isinstance(err, MigrationTransactionError):
                raise _left_open(namespace, migration.number, rollback_err) from err
            if _MAY_STILL_BE_OPEN in str(err):
                raise err
            still_open = _still_open(err, rollback_err)
        else:
            raise
        # Raised outside the rollback's handler, so the original is its context.
        raise still_open


def _attempt(
    conn: sqlite3.Connection,
    namespace: str,
    migration: Migration,
    highest: int,
    read_time: Clock,
) -> bool:
    """The attempt inside the transaction ``_apply_one`` began; a raise leaves
    any rollback still owed to ``_apply_one``, and a migration's own exception
    goes on as itself."""
    number = migration.number
    recorded = schema_version(conn, namespace)
    if recorded > highest:
        raise SchemaTooNewError(namespace, recorded, highest)
    if recorded >= number:
        # Another connection applied it between the first read and the lock.
        conn.execute("ROLLBACK")
        return False
    conn.execute(_CREATE_LEDGER)
    conn.execute(f"SAVEPOINT {_SAVEPOINT}")
    migration.apply(conn)
    try:
        conn.execute(f"RELEASE {_SAVEPOINT}")
    except Exception as err:
        # All the helper observes is that its RELEASE failed after the
        # migration returned, with any Exception (SQLite's own error, an
        # authorizer's refusal, a MemoryError; any other exception goes on as
        # itself): the savepoint may have been
        # gone (removed by a commit, a rollback, executescript or releasing
        # it), or still there (an interrupt from a progress handler, for
        # example).
        raise _release_failed(namespace, number) from err
    applied_at = read_time()
    if not isinstance(applied_at, str) or not applied_at:
        raise TypeError(f"the clock must return a non-empty string, not {applied_at!r}")
    conn.execute(
        f"INSERT INTO {LEDGER_TABLE} (namespace, version, applied_at) VALUES (?, ?, ?)",
        (namespace, number, applied_at),
    )
    conn.execute("COMMIT")
    return True


def _left_open(
    namespace: str, number: int, rollback_err: Exception
) -> MigrationTransactionError:
    """The error for an attempt that failed when rolling back after it failed
    too, so its transaction may still be open; it says what that transaction
    holds, never what was or was not recorded."""
    return MigrationTransactionError(
        f"applying migration {number} of namespace {namespace!r} failed, and rolling back "
        f"after it failed too ({rollback_err!r}), {_MAY_STILL_BE_OPEN}; {_STILL_HOLDS}"
    )


def _still_open(
    err: MigrationTransactionError, rollback_err: Exception
) -> MigrationTransactionError:
    """``err`` again, saying its transaction may still be open and what it
    holds, for when the last rollback after it failed and left the transaction
    open; its cause is ``err``'s cause. The release error's saying this
    attempt recorded nothing is dropped: with the transaction open, that is
    not for the helper to say."""
    text = str(err)
    outcome = f"; {_RELEASE_OUTCOME}"
    if text.endswith(outcome):
        text = text[: -len(outcome)] + "; anything already committed is not undone"
    still_open = MigrationTransactionError(
        f"{text}; rolling back after that failed too ({rollback_err!r}), "
        f"{_MAY_STILL_BE_OPEN}; {_STILL_HOLDS}"
    )
    if err.__cause__ is not None:
        still_open.__cause__ = err.__cause__
    return still_open


def _release_failed(namespace: str, number: int) -> MigrationTransactionError:
    """The error for a migration that returned when the helper's release of
    its savepoint then failed.

    It states only what the helper observed and does: the release failed,
    perhaps because the savepoint was gone, perhaps with it still there. It
    makes no claim about whether the migration committed, and promises
    nothing about what the rollback leaves (under a caller's
    ``journal_mode=OFF`` SQLite's rollback is undefined).
    """
    return MigrationTransactionError(
        f"migration {number} of namespace {namespace!r} returned, and the helper's "
        "release of its savepoint then failed (for example because the migration "
        f"committed, rolled back, ran executescript or released it); {_RELEASE_OUTCOME}"
    )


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


def _table_exists(conn: sqlite3.Connection, table: str) -> bool:
    row = conn.execute(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", (table,)
    ).fetchone()
    return row is not None
