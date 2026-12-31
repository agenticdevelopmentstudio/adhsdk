"""What the package's tests share: a temporary directory and connections closed for them.

Every test reaches a database only under its own temporary directory.
"""
from __future__ import annotations

import sqlite3
import tempfile
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

from apt_local import records
from apt_local.database import open_database, open_database_readonly
from apt_local.migrations import Migration

from legacy_fixture import REFERENCING_TABLE, build_legacy_database

# Times the record store's tests pass as `now`, in order.
T1 = "2026-01-01T00:00:00+00:00"
T2 = "2026-01-02T00:00:00+00:00"
T3 = "2026-01-03T00:00:00+00:00"
T4 = "2026-01-04T00:00:00+00:00"


# The columns the record store's tables must have, in order.
RECORDS_COLUMNS = [
    "id",
    "project_id",
    "layer",
    "kind",
    "ref",
    "source_key",
    "title",
    "content",
    "content_hash",
    "size_bytes",
    "frontmatter",
    "visibility",
    "stage",
    "current_version",
    "occurred_at",
    "changed_at",
    "origin_uri",
    "origin_rev",
    "collector",
    "seen_at",
    "created_at",
    "updated_at",
    "deleted_at",
]

VERSIONS_COLUMNS = [
    "id",
    "document_id",
    "version",
    "content",
    "content_hash",
    "size_bytes",
    "frontmatter",
    "title",
    "created_at",
]

class TemporaryDirectoryTestCase(unittest.TestCase):
    """A test case with ``self.tmp``, a directory removed when the test ends."""

    def setUp(self) -> None:
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.tmp = Path(directory.name).resolve()

    def open(self, path: Path) -> sqlite3.Connection:
        """open_database, closed when the test ends."""
        conn = open_database(path)
        self.addCleanup(conn.close)
        return conn

    def open_readonly(self, path: Path) -> Optional[sqlite3.Connection]:
        """open_database_readonly, closed when the test ends."""
        conn = open_database_readonly(path)
        if conn is not None:
            self.addCleanup(conn.close)
        return conn

    def plain(self, path: Path) -> sqlite3.Connection:
        """A connection made by the sqlite3 module alone, closed when the test ends."""
        conn = sqlite3.connect(str(path))
        self.addCleanup(conn.close)
        return conn


class StoreTestCase(TemporaryDirectoryTestCase):
    """A test case with ``self.conn``, a new database the record store has been opened on."""

    def setUp(self) -> None:
        super().setUp()
        self.path = self.tmp / "store.db"
        self.conn = self.open(self.path)
        records.open_store(self.conn)

    def put(
        self,
        ref: str = "a.md",
        content: str = "one",
        *,
        project_id: Optional[str] = "p1",
        kind: str = "doc",
        now: Optional[str] = T1,
        **more: Any,
    ) -> str:
        """records.upsert with a project, a kind and a time filled in; what it returned."""
        return records.upsert(
            self.conn, project_id=project_id, kind=kind, ref=ref, content=content, now=now, **more
        )

    def record(self, ref: str = "a.md", *, project_id: str = "p1", kind: str = "doc") -> Dict[str, Any]:
        """The one record of the project, kind and ref, live or tombstoned."""
        found = [
            row
            for row in records.get(self.conn, project_id, kind, include_deleted=True)
            if row["ref"] == ref
        ]
        self.assertEqual(len(found), 1, f"records for {project_id!r} {kind!r} {ref!r}")
        return found[0]

    def count(self, table: str) -> int:
        """How many rows the table holds."""
        return int(self.conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0])


# The store's three tables, and the column each one's rows are read in order of.
STORE_TABLES_BY_KEY = {
    "records": "id",
    "record_versions": "version",
    "record_links": "derived_id",
}


class LegacyTestCase(TemporaryDirectoryTestCase):
    """A test case with ``self.conn`` on a copy of the fixture database, the store not yet opened.

    The database is built new under the test's temporary directory, in
    narratives' shape (``legacy_fixture``). ``FOREIGN_KEYS`` says whether the
    connection enforces foreign keys; SQLite's default, and narratives', is
    that it does not.
    """

    FOREIGN_KEYS = False

    def setUp(self) -> None:
        super().setUp()
        self.path = build_legacy_database(self.tmp / "narratives.db")
        self.conn = self.connect()

    def connect(self) -> sqlite3.Connection:
        """Another connection to the database, with the test case's foreign-key setting."""
        conn = self.open(self.path)
        if self.FOREIGN_KEYS:
            conn.execute("PRAGMA foreign_keys = ON")
        return conn

    def legacy_state(self) -> Dict[str, Any]:
        """What a failed change must leave as it was: see ``database_state``."""
        return database_state(self.conn)


class AdoptedTestCase(LegacyTestCase):
    """A test case whose fixture database the store has been opened on, once.

    What the database held before is kept: ``before_records`` by ``id``,
    ``before_versions`` by ``record_id`` and ``version``, ``before_links``,
    and the referencing table's rows and definition. ``applied`` is what
    ``open_store`` returned; ``after_records`` and ``after_versions`` are the
    rebuilt rows, the versions by ``document_id`` and ``version``.
    """

    def setUp(self) -> None:
        super().setUp()
        self.prepare()
        self.before_records = rows_by(self.conn, "records", "id")
        self.before_versions = rows_by(self.conn, "record_versions", "record_id", "version")
        self.before_links = all_rows(self.conn, "record_links", "derived_id, raw_id")
        self.before_referencing = all_rows(self.conn, REFERENCING_TABLE)
        self.before_definition = table_definition(self.conn, REFERENCING_TABLE)
        self.applied = records.open_store(self.conn)
        self.after_records = rows_by(self.conn, "records", "id")
        self.after_versions = rows_by(self.conn, "record_versions", "document_id", "version")

    def prepare(self) -> None:
        """Change the fixture database before the store is opened; nothing by default."""


def all_rows(conn: sqlite3.Connection, table: str, order_by: str = "rowid") -> List[Dict[str, Any]]:
    """Every row of the table as a dict, in ``order_by`` order."""
    return [dict(row) for row in conn.execute(f"SELECT * FROM {table} ORDER BY {order_by}")]


def rows_by(conn: sqlite3.Connection, table: str, *key: str) -> Dict[Tuple[Any, ...], Dict[str, Any]]:
    """The table's rows as dicts, keyed by the values of the ``key`` columns."""
    return {tuple(row[name] for name in key): row for row in all_rows(conn, table)}


def schema_rows(conn: sqlite3.Connection) -> List[Tuple[str, str, str, Optional[str]]]:
    """Every table, index, trigger and view of the database: type, name, table and definition."""
    rows = conn.execute("SELECT type, name, tbl_name, sql FROM sqlite_master ORDER BY type, name")
    return [(row[0], row[1], row[2], row[3]) for row in rows]


def table_definition(conn: sqlite3.Connection, table: str) -> str:
    """The statement the database holds for the table."""
    row = conn.execute(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?", (table,)
    ).fetchone()
    return str(row[0])


def database_state(conn: sqlite3.Connection) -> Dict[str, Any]:
    """The schema, the rows of the three record tables and of the referencing table, and user_version."""
    state: Dict[str, Any] = {"schema": schema_rows(conn), "user_version": user_version(conn)}
    for table in list(STORE_TABLES_BY_KEY) + [REFERENCING_TABLE]:
        state[table] = all_rows(conn, table)
    return state


def table_shape(conn: sqlite3.Connection, table: str) -> Dict[str, Any]:
    """What ``PRAGMA table_info`` and ``PRAGMA index_list`` say of the table.

    The columns are whole rows (position, name, type, not-null, default,
    primary key). An index is its name, whether it is unique, where it came
    from and its columns, sorted by name.
    """
    columns = [tuple(row) for row in conn.execute(f"PRAGMA table_info({table})")]
    indexes = []
    for row in conn.execute(f"PRAGMA index_list({table})").fetchall():
        name = row[1]
        indexed = [info[2] for info in conn.execute(f"PRAGMA index_info({name})").fetchall()]
        indexes.append((name, row[2], row[3], indexed))
    return {"columns": columns, "indexes": sorted(indexes)}


def foreign_key_violations(conn: sqlite3.Connection) -> List[Tuple[Any, ...]]:
    """The rows of ``PRAGMA foreign_key_check``: empty when every reference finds its row."""
    return [tuple(row) for row in conn.execute("PRAGMA foreign_key_check")]


def column_names(conn: sqlite3.Connection, table: str) -> List[str]:
    """The table's column names, in the order the table declares them."""
    return [row["name"] for row in conn.execute(f"PRAGMA table_info({table})")]


def recording(number: int, log: List[int], statements: Sequence[str] = ()) -> Migration:
    """A migration that runs the statements, then appends its number to ``log``."""

    def apply(conn: sqlite3.Connection) -> None:
        for statement in statements:
            conn.execute(statement)
        log.append(number)

    return Migration(number, apply)


def failing(number: int, error: BaseException, statements: Sequence[str] = ()) -> Migration:
    """A migration that runs the statements, then raises ``error``."""

    def apply(conn: sqlite3.Connection) -> None:
        for statement in statements:
            conn.execute(statement)
        raise error

    return Migration(number, apply)


def table_names(conn: sqlite3.Connection) -> List[str]:
    """The names of the database's tables, sorted."""
    rows = conn.execute("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")
    return [row[0] for row in rows]


def user_version(conn: sqlite3.Connection) -> int:
    return int(conn.execute("PRAGMA user_version").fetchone()[0])

