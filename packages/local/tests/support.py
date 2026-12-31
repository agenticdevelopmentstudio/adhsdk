"""What the package's tests share: a temporary directory and connections closed for them.

Every test reaches a database only under its own temporary directory.
"""
from __future__ import annotations

import sqlite3
import tempfile
import unittest
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence

from apt_local import records
from apt_local.database import open_database, open_database_readonly
from apt_local.migrations import Migration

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

