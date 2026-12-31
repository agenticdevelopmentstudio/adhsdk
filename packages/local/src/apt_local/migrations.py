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

Before a migration runs, the helper inserts a mark of that attempt's own, a
fresh random value, into ``apt_local_migration_marks`` in the same
transaction. A mark that is in the file once what is open is rolled back
proves the migration committed inside that transaction, but only when the
connection's journal mode is not OFF. Under a caller's ``PRAGMA
journal_mode=OFF`` SQLite's rollback is undefined and the mark can survive it,
so the helper reads ``PRAGMA journal_mode`` before it decides what a found
mark means, and under OFF a found mark proves nothing: the outcome is exactly
as for an absent mark (the helper neither claims a commit nor promises the
file is as it was), and the found mark is still deleted as cleanup when it can
be. A read of the mode that fails proves nothing, like a lookup that fails. A
mark that is not there proves nothing either way: SQLite's own rollback of the whole
transaction takes it away, but so does a rollback by the migration, and what
the migration commits after that (a commit, a schema statement, which commits
at once outside a transaction, or ``executescript``) is outside the helper's
transaction, leaves no mark and is not undone, while what it leaves open the
helper still rolls back. So the helper claims only what
the mark proves. When the mark is absent it says only that it rolled back what
was still open and recorded nothing. A lookup of the mark that fails (for
example ``database is locked``, when another connection takes the file's lock
right after the helper's rollback) proves nothing either, so after a raise the
migration's own error then reaches the caller as itself.

No connection reads or deletes another attempt's mark, so a second connection
migrating the same file cannot take it away. The marks table, like the ledger,
is created once and kept, never dropped: SQLite refuses ``DROP TABLE`` while
another statement on the connection is still reading, which would fail a
correct migration for a caller with an unfinished ``SELECT``. The mark is
looked up in one statement, and a missing table is read as a missing mark (in
a file that held none, the transaction that created it is the one rolled
back). On success the mark is deleted and the ledger row written in the same
transaction, so the ledger holds only rows of applied migrations and that
attempt leaves no mark. A mark can be left behind, for example after a cleanup
that failed (a read of the journal mode that failed included), by a process that ended after a migration's commit and before its
cleanup ran, or by a migration that breaks the rules above (one that commits,
opens a savepoint of the same name again and returns, when a step after the
helper's release of it then fails, such as the clock); such a mark is
harmless: nothing counts or reads it.

Whatever fails once a migration's transaction is begun, with any exception,
the helper rolls back what is still open before the exception goes on, so no
transaction is left open and the file's write lock is not held. Only a
rollback that fails itself can leave one open, and the error then says so: a
``MigrationTransactionError`` that reaches the caller with a transaction open
says it may still be open, and one that reaches the caller with none open
never says so.

Besides a migration's own statements, applying it runs ``BEGIN IMMEDIATE``, a
savepoint and its release, ``COMMIT`` or ``ROLLBACK``, a ``SELECT`` on
``sqlite_master``, a read of ``PRAGMA journal_mode``, and ``CREATE TABLE IF
NOT EXISTS``, ``INSERT``, ``DELETE`` and ``SELECT`` on the helper's two tables, ``apt_local_migrations`` and
``apt_local_migration_marks``; an authorizer of the caller's must allow them.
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

# Each attempt's mark, the helper's like the ledger, and like it created once
# and kept. A successful attempt deletes its own mark; a mark can be left
# behind, for example after a cleanup that failed (a read of the journal mode
# included), a process that ended before
# its cleanup ran, or a migration that commits and reopens the helper's
# savepoint when a step after the helper's release then fails; such a mark is
# never counted.
MARKS_TABLE = "apt_local_migration_marks"

_CREATE_MARKS = f"CREATE TABLE IF NOT EXISTS {MARKS_TABLE} (mark TEXT PRIMARY KEY)"

_SAVEPOINT = "apt_local_migration"

# What a MigrationTransactionError says when, and only when, the transaction
# it leaves is still open.
_MAY_STILL_BE_OPEN = "so its transaction may still be open"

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
    transaction is committed here. When one raises, what of it is still open
    is rolled back, this attempt records nothing for it, later ones do not run and
    earlier ones stay. Its own exception reaches the caller, unless its
    attempt's mark shows that it committed inside the helper's transaction
    (a found mark shows that only when the connection's journal mode is not
    OFF: under ``PRAGMA journal_mode=OFF`` SQLite's rollback is undefined, a
    found mark proves nothing, the outcome is as for an absent mark, and the
    mark is still deleted when it can be): then what reaches the caller is ``MigrationTransactionError``, raised from
    its exception, and so it is when deleting that found mark, or the rollback
    before the mark is looked up, fails (an exception that is not an
    ``Exception``, such as ``KeyboardInterrupt``, reaches the caller as
    itself). A lookup of the mark, or a read of the journal mode, that fails
    proves nothing, so the migration's own exception then reaches the caller
    as itself. An absent
    mark proves nothing either way about a commit: what a migration left open after
    rolling the helper's transaction back is rolled back here, and what it
    committed (a commit, a schema statement, which commits at once outside a
    transaction, or ``executescript``) is not undone, and is neither reported
    nor ruled out. A call made with a transaction already open is refused,
    and that transaction is left as it was. Whatever fails once this has
    begun a migration's transaction, and with any exception, no transaction
    is left open when this raises: what is still open is rolled back first.
    Only a rollback that fails itself can leave one open, and the error then
    says so: ``MigrationTransactionError`` saying the rollback failed and the
    transaction may still be open, raised from the original; for one that is
    already a ``MigrationTransactionError``, one with its text that adds the
    transaction may still be open, with its cause and the original as its
    context; for one that is not an ``Exception``, the original itself, the
    rollback's failure as its context. A ``MigrationTransactionError`` that
    reaches the caller with no transaction open never says one may be.
    Besides each migration's own statements, this runs ``BEGIN IMMEDIATE``, a
    savepoint and its release, ``COMMIT`` or ``ROLLBACK``, a ``SELECT`` on
    ``sqlite_master``, a read of ``PRAGMA journal_mode``, and ``CREATE TABLE
    IF NOT EXISTS``, ``INSERT``,
    ``DELETE`` and ``SELECT`` on the helper's two tables
    (``apt_local_migrations`` and ``apt_local_migration_marks``), so an
    authorizer of the caller's must allow them: one that denies any of them
    fails the migration like any other failure.
    ``clock`` gives the time recorded for each migration (``utc_now`` when
    none is given).

    Raises ``MigrationListError`` for a list with a gap, a repeat or a first
    number other than 1, ``SchemaTooNewError`` when the database is ahead of
    the list, and ``MigrationTransactionError`` when the connection already
    has a transaction open, when a migration that raised has a mark that
    proves it committed the helper's transaction (never under journal mode
    OFF), when the rollback after a
    migration that raised, or deleting its found mark, fails, and when a
    migration returned and the helper's release of its savepoint then failed,
    whatever the release raised (with the release's error as its cause, no claim about a commit unless
    its mark was found, and the cleanup's failure as its cause instead when
    the rollback, the lookup of the mark or deleting it failed).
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
    helper's release, the clock, the ledger row, deleting the mark, the
    commit or the helper's own cleanup), what is still open is rolled back
    here before it goes on, so no transaction is left open. When that
    rollback fails too and the transaction is still open, the original is
    never hidden and the error says the transaction may still be open: an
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
        except BaseException as rollback_err:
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
    any rollback still owed to it."""
    number = migration.number
    mark = uuid.uuid4().hex
    recorded = schema_version(conn, namespace)
    if recorded > highest:
        raise SchemaTooNewError(namespace, recorded, highest)
    if recorded >= number:
        # Another connection applied it between the first read and the lock.
        conn.execute("ROLLBACK")
        return False
    conn.execute(_CREATE_LEDGER)
    conn.execute(_CREATE_MARKS)
    conn.execute(f"INSERT INTO {MARKS_TABLE} (mark) VALUES (?)", (mark,))
    conn.execute(f"SAVEPOINT {_SAVEPOINT}")

    try:
        migration.apply(conn)
    except BaseException as err:
        _after_raise(conn, namespace, number, mark, err)
        # Re-raised here, outside every handler of the cleanup's own errors,
        # so a lookup that failed is not chained to the migration's error.
        raise

    try:
        conn.execute(f"RELEASE {_SAVEPOINT}")
    except Exception as err:
        # All the helper observes is that its RELEASE failed after the
        # migration returned, whatever it raised (SQLite's own error, an
        # authorizer's refusal, a MemoryError): the savepoint may have been
        # gone (removed by a commit, a rollback, executescript or releasing
        # it), or still there (an interrupt from a progress handler, for
        # example). This always raises.
        _after_release_failed(conn, namespace, number, mark, err)

    applied_at = read_time()
    if not isinstance(applied_at, str) or not applied_at:
        raise TypeError(f"the clock must return a non-empty string, not {applied_at!r}")
    _forget_mark(conn, mark)
    conn.execute(
        f"INSERT INTO {LEDGER_TABLE} (namespace, version, applied_at) VALUES (?, ?, ?)",
        (namespace, number, applied_at),
    )
    conn.execute("COMMIT")
    return True


def _after_raise(
    conn: sqlite3.Connection,
    namespace: str,
    number: int,
    mark: str,
    err: BaseException,
) -> None:
    """Clean up after a migration that raised; raise what replaces its error.

    Returns, so the caller re-raises the migration's own error, when the
    attempt's mark is not in the file, when it is there but proves nothing
    (journal mode OFF), or when looking it up or reading the mode fails (none
    proves anything about a commit), and for an error that is not an ``Exception``
    (``KeyboardInterrupt``, ``SystemExit``) whatever happened. Raises
    ``MigrationTransactionError`` from ``err`` when the mark is found and
    proves a commit, and also when the rollback before the lookup, or
    deleting a found mark that proves a commit, fails.
    """
    replace = isinstance(err, Exception)
    try:
        _roll_back(conn)
    except Exception as cleanup_err:
        if replace:
            raise _rollback_failed(namespace, number, cleanup_err) from err
        return
    try:
        found, proves_commit = _look_up_mark(conn, mark)
    except Exception:
        # A lookup that fails proves nothing: the migration's own error
        # reaches the caller, as it would with the mark absent.
        return
    if not found:
        return
    replace = replace and proves_commit
    try:
        _delete_found_mark(conn, mark)
    except Exception as cleanup_err:
        if replace:
            raise _committed_then_raised(namespace, number, cleanup_err) from err
        return
    if replace:
        raise _committed_then_raised(namespace, number) from err


def _after_release_failed(
    conn: sqlite3.Connection,
    namespace: str,
    number: int,
    mark: str,
    release_err: Exception,
) -> None:
    """Clean up after a migration that returned when the helper's release of
    its savepoint failed, then raise ``MigrationTransactionError``.

    Its cause is the failed ``RELEASE`` (``release_err``), or the cleanup's
    failure when the rollback, the lookup or deleting a found mark that
    proves a commit failed; a lookup that failed makes no claim about a
    commit, and a found mark that proves nothing (journal mode OFF) is
    reported as an absent one.
    """
    try:
        _roll_back(conn)
        found, proves_commit = _look_up_mark(conn, mark)
    except Exception as cleanup_err:
        raise _release_failed(namespace, number, None, cleanup_err) from cleanup_err
    if found:
        try:
            _delete_found_mark(conn, mark)
        except Exception as cleanup_err:
            if proves_commit:
                raise _release_failed(namespace, number, True, cleanup_err) from cleanup_err
    raise _release_failed(namespace, number, proves_commit) from release_err


def _delete_found_mark(conn: sqlite3.Connection, mark: str) -> None:
    """Delete this attempt's mark, found after the rollback, in a transaction
    of its own.

    A mark found there proves the migration committed inside the helper's
    transaction only when the connection's journal mode is not OFF
    (``_look_up_mark``); under OFF it is deleted all the same, as cleanup.
    Only this attempt's mark is deleted.
    """
    conn.execute("BEGIN IMMEDIATE")
    try:
        _forget_mark(conn, mark)
        conn.execute("COMMIT")
    except BaseException:
        _roll_back(conn)
        raise


def _look_up_mark(conn: sqlite3.Connection, mark: str) -> Tuple[bool, bool]:
    """Whether this attempt's mark is in the file, and whether that proves a
    commit, after the rollback.

    This is where every path decides what a found mark means. A found mark
    proves the migration committed inside the helper's transaction only when
    the connection's journal mode is not OFF: under ``journal_mode=OFF``
    SQLite's rollback is undefined and the mark can survive it, so a found
    mark then proves nothing. The mode is read here, once per attempt, and
    only when the mark is found; a read that fails is raised like a lookup
    that fails, and proves nothing either way.
    """
    if not _mark_is_in_the_file(conn, mark):
        return False, False
    row = conn.execute("PRAGMA journal_mode").fetchone()
    return True, row is not None and str(row[0]).lower() != "off"


def _mark_is_in_the_file(conn: sqlite3.Connection, mark: str) -> bool:
    """Whether this attempt's mark is in the file, asked in one statement.

    A marks table that is absent means the mark is absent: the table is never
    dropped, so it is missing only from a file that held none before, where
    the transaction that created it is the one rolled back. Any other failure
    is raised, and proves nothing either way.
    """
    try:
        found = conn.execute(f"SELECT 1 FROM {MARKS_TABLE} WHERE mark = ?", (mark,)).fetchone()
    except sqlite3.OperationalError as err:
        if "no such table" in str(err):
            return False
        raise
    return found is not None


def _forget_mark(conn: sqlite3.Connection, mark: str) -> None:
    """Delete this attempt's mark; the marks table is kept, even when empty.

    Never ``DROP TABLE``: SQLite refuses it while another statement on the
    connection is still reading, and a caller may hold an unfinished cursor.
    """
    conn.execute(f"DELETE FROM {MARKS_TABLE} WHERE mark = ?", (mark,))


def _roll_back(conn: sqlite3.Connection) -> None:
    if conn.in_transaction:
        conn.execute("ROLLBACK")


def _committed_then_raised(
    namespace: str, number: int, cleanup_err: Optional[BaseException] = None
) -> MigrationTransactionError:
    """The error for a migration that raised after its mark proved it committed
    the helper's transaction; ``cleanup_err`` when deleting the mark failed."""
    if cleanup_err is not None:
        return MigrationTransactionError(
            f"migration {number} of namespace {namespace!r} failed, and cleaning up after it "
            f"failed too ({cleanup_err!r}); what it committed may still be in the database, "
            "and this attempt recorded nothing for it"
        )
    return MigrationTransactionError(
        f"migration {number} of namespace {namespace!r} failed after committing the "
        "transaction it ran in; this attempt recorded nothing for it, and what it committed "
        "may still be in the database"
    )


def _rollback_failed(
    namespace: str, number: int, cleanup_err: BaseException
) -> MigrationTransactionError:
    """The error for a migration that raised when the rollback after it failed."""
    return MigrationTransactionError(
        f"migration {number} of namespace {namespace!r} failed, and rolling back after it "
        f"failed too ({cleanup_err!r}); this attempt recorded nothing for it"
    )


def _left_open(
    namespace: str, number: int, rollback_err: BaseException
) -> MigrationTransactionError:
    """The error for an attempt that failed when rolling back after it failed
    too, so its transaction may still be open."""
    return MigrationTransactionError(
        f"applying migration {number} of namespace {namespace!r} failed, and rolling back "
        f"after it failed too ({rollback_err!r}), {_MAY_STILL_BE_OPEN}; "
        "this attempt recorded nothing for it"
    )


def _still_open(
    err: MigrationTransactionError, rollback_err: BaseException
) -> MigrationTransactionError:
    """``err`` again, saying its transaction may still be open, for when the
    last rollback after it failed and left the transaction open; its cause is
    ``err``'s cause."""
    still_open = MigrationTransactionError(
        f"{err}; rolling back after that failed too ({rollback_err!r}), {_MAY_STILL_BE_OPEN}"
    )
    if err.__cause__ is not None:
        still_open.__cause__ = err.__cause__
    return still_open


def _release_failed(
    namespace: str,
    number: int,
    mark_found: Optional[bool],
    cleanup_err: Optional[BaseException] = None,
) -> MigrationTransactionError:
    """The error for a migration that returned when the helper's release of
    its savepoint then failed.

    It states only what the helper observed: that release failed, perhaps
    because the savepoint was gone, perhaps with it still there.
    ``mark_found`` is True when the attempt's mark proved a commit, False
    when the mark was absent or proved nothing (journal mode OFF) and None
    when the rollback or the lookup failed (``cleanup_err``): neither of those
    proves anything either way, so the text then makes no claim about a commit.
    """
    text = (
        f"migration {number} of namespace {namespace!r} returned, and the helper's "
        "release of its savepoint then failed (for example because the savepoint was "
        "gone, removed by a commit, a rollback, executescript, or releasing it); "
        "this attempt recorded nothing for it"
    )
    if mark_found is None:
        text += (
            f", and cleaning up after it failed ({cleanup_err!r}), "
            "so whether it committed is not known"
        )
    elif mark_found:
        text += ", and what it committed may still be in the database"
        if cleanup_err is not None:
            text += f"; deleting its mark failed ({cleanup_err!r})"
    else:
        text += (
            "; what was still open is rolled back, and anything it committed (a commit, "
            "a schema statement outside a transaction, or executescript) is not undone"
        )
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


def _table_exists(conn: sqlite3.Connection, table: str) -> bool:
    row = conn.execute(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", (table,)
    ).fetchone()
    return row is not None
