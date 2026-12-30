"""What the package's tests share: a temporary directory and connections closed for them.

Every test reaches a database only under its own temporary directory.
"""
from __future__ import annotations

import sqlite3
import tempfile
import unittest
from pathlib import Path
from typing import List, Optional, Sequence

from apt_local.database import open_database, open_database_readonly
from apt_local.migrations import Migration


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

