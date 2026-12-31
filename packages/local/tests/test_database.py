"""Opening a database at the path the caller gives (apt_local.database)."""
from __future__ import annotations

import os
import sqlite3
import time
import unittest
from pathlib import Path

from apt_local.database import open_database, open_database_readonly

from support import TemporaryDirectoryTestCase, table_names, user_version


def make_database(path: Path) -> None:
    """A database made by the sqlite3 module alone: one table, two rows, user_version 9."""
    path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(path))
    try:
        conn.execute("CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT NOT NULL)")
        conn.execute("INSERT INTO notes (id, body) VALUES (1, 'first'), (2, 'second')")
        conn.execute("PRAGMA user_version = 9")
        conn.commit()
    finally:
        conn.close()


class OpenForWritingTests(TemporaryDirectoryTestCase):
    def test_open_creates_the_file_and_its_parent_directory(self) -> None:
        path = self.tmp / "data" / "store.db"
        self.open(path)
        self.assertTrue((self.tmp / "data").is_dir())
        self.assertTrue(path.is_file())

    def test_open_creates_several_missing_parent_levels(self) -> None:
        path = self.tmp / "one" / "two" / "three" / "store.db"
        self.open(path)
        self.assertTrue(path.is_file())

    def test_open_returns_rows_readable_by_column_name(self) -> None:
        conn = self.open(self.tmp / "store.db")
        conn.execute("CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)")
        conn.execute("INSERT INTO notes (id, body) VALUES (1, 'first')")
        row = conn.execute("SELECT id, body FROM notes").fetchone()
        self.assertEqual(row["id"], 1)
        self.assertEqual(row["body"], "first")

    def test_open_leaves_an_existing_databases_tables(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        conn = self.open(path)
        definitions = conn.execute("SELECT type, name, sql FROM sqlite_master").fetchall()
        self.assertEqual(
            [tuple(row) for row in definitions],
            [("table", "notes", "CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT NOT NULL)")],
        )

    def test_open_leaves_an_existing_databases_rows(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        conn = self.open(path)
        rows = conn.execute("SELECT id, body FROM notes ORDER BY id").fetchall()
        self.assertEqual([tuple(row) for row in rows], [(1, "first"), (2, "second")])

    def test_open_leaves_an_existing_databases_user_version(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        self.assertEqual(user_version(self.open(path)), 9)

    def test_open_leaves_an_existing_databases_bytes(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        before = path.read_bytes()
        conn = self.open(path)
        conn.execute("SELECT count(*) FROM notes").fetchone()
        conn.close()
        self.assertEqual(path.read_bytes(), before)

    def test_open_sets_no_pragma(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        plain = self.plain(path)
        conn = self.open(path)
        for pragma in ("foreign_keys", "journal_mode", "synchronous", "user_version"):
            with self.subTest(pragma=pragma):
                self.assertEqual(
                    conn.execute(f"PRAGMA {pragma}").fetchone()[0],
                    plain.execute(f"PRAGMA {pragma}").fetchone()[0],
                )

    def test_open_takes_a_path_with_spaces_and_non_ascii_characters(self) -> None:
        path = self.tmp / "données 日本" / "café ü.db"
        conn = self.open(path)
        conn.execute("CREATE TABLE made (a)")
        conn.execute("INSERT INTO made (a) VALUES (3)")
        conn.commit()
        self.assertEqual([entry.name for entry in path.parent.iterdir()], ["café ü.db"])
        reader = self.open_readonly(path)
        self.assertEqual(reader.execute("SELECT a FROM made").fetchone()["a"], 3)

    def test_open_takes_the_path_as_a_str_and_as_a_path(self) -> None:
        as_str = self.open(str(self.tmp / "str" / "store.db"))
        as_str.execute("CREATE TABLE made (a)")
        as_path = self.open(self.tmp / "path" / "store.db")
        as_path.execute("CREATE TABLE made (a)")
        self.assertTrue((self.tmp / "str" / "store.db").is_file())
        self.assertTrue((self.tmp / "path" / "store.db").is_file())

    def test_open_uses_a_relative_path_as_given(self) -> None:
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(str(self.tmp))
        conn = self.open(Path("relative") / "store.db")
        conn.execute("CREATE TABLE made (a)")
        self.assertTrue((self.tmp / "relative" / "store.db").is_file())
        self.assertEqual(sorted(entry.name for entry in self.tmp.iterdir()), ["relative"])

    def test_open_fails_at_once_on_a_file_that_is_not_a_database(self) -> None:
        path = self.tmp / "notes.txt"
        path.write_bytes(b"not a database, just text\n" * 100)
        with self.assertRaises(sqlite3.DatabaseError):
            open_database(path)

    def test_open_fails_on_a_directory(self) -> None:
        with self.assertRaises(sqlite3.DatabaseError):
            open_database(self.tmp)

    @unittest.skipIf(os.geteuid() == 0, "the superuser can write in any directory")
    def test_open_fails_in_a_directory_that_cannot_be_written(self) -> None:
        closed = self.tmp / "closed"
        closed.mkdir()
        os.chmod(str(closed), 0o555)
        self.addCleanup(os.chmod, str(closed), 0o755)
        with self.assertRaises(sqlite3.OperationalError):
            open_database(closed / "store.db")
        with self.assertRaises(PermissionError):
            open_database(closed / "deeper" / "store.db")
        self.assertEqual(list(closed.iterdir()), [])

    def test_open_waits_no_longer_than_the_timeout_for_a_lock(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        holder = self.plain(path)
        holder.execute("BEGIN EXCLUSIVE")
        started = time.monotonic()
        with self.assertRaises(sqlite3.OperationalError):
            open_database(path, timeout=0.05)
        # The sqlite3 module's own default would wait 5 seconds.
        self.assertLess(time.monotonic() - started, 3.0)
        holder.execute("ROLLBACK")


class OpenReadOnlyTests(TemporaryDirectoryTestCase):
    def test_readonly_returns_none_when_no_file_is_there(self) -> None:
        self.assertIsNone(open_database_readonly(self.tmp / "store.db"))

    def test_readonly_creates_neither_the_file_nor_its_directory(self) -> None:
        path = self.tmp / "missing" / "store.db"
        self.assertIsNone(open_database_readonly(path))
        self.assertFalse(path.exists())
        self.assertFalse((self.tmp / "missing").exists())
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_readonly_reads_rows_by_column_name(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        conn = self.open_readonly(path)
        self.assertIsNotNone(conn)
        row = conn.execute("SELECT id, body FROM notes WHERE id = 2").fetchone()
        self.assertEqual(row["id"], 2)
        self.assertEqual(row["body"], "second")

    def test_readonly_refuses_an_insert(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        conn = self.open_readonly(path)
        with self.assertRaises(sqlite3.OperationalError):
            conn.execute("INSERT INTO notes (id, body) VALUES (3, 'third')")
        conn.rollback()
        self.assertEqual(conn.execute("SELECT count(*) FROM notes").fetchone()[0], 2)

    def test_readonly_refuses_a_create_table(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        conn = self.open_readonly(path)
        with self.assertRaises(sqlite3.OperationalError):
            conn.execute("CREATE TABLE more (a)")
        self.assertEqual(table_names(conn), ["notes"])

    def test_readonly_refuses_an_update_and_a_delete(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        conn = self.open_readonly(path)
        for statement in ("UPDATE notes SET body = 'changed'", "DELETE FROM notes"):
            with self.subTest(statement=statement):
                with self.assertRaises(sqlite3.OperationalError):
                    conn.execute(statement)
                conn.rollback()

    def test_readonly_leaves_the_files_bytes_and_modification_time(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        before_bytes = path.read_bytes()
        before_time = path.stat().st_mtime_ns
        conn = open_database_readonly(path)
        conn.execute("SELECT id, body FROM notes").fetchall()
        with self.assertRaises(sqlite3.OperationalError):
            conn.execute("INSERT INTO notes (id, body) VALUES (3, 'third')")
        conn.close()
        self.assertEqual(path.read_bytes(), before_bytes)
        self.assertEqual(path.stat().st_mtime_ns, before_time)
        self.assertEqual([entry.name for entry in self.tmp.iterdir()], ["store.db"])

    def test_readonly_opens_a_path_with_spaces_and_uri_characters(self) -> None:
        path = self.tmp / "my folder" / "data #1?mode=rw %41&x.db"
        make_database(path)
        conn = self.open_readonly(path)
        self.assertEqual(conn.execute("SELECT body FROM notes WHERE id = 1").fetchone()["body"], "first")
        with self.assertRaises(sqlite3.OperationalError):
            conn.execute("INSERT INTO notes (id, body) VALUES (3, 'third')")
        self.assertEqual(
            [entry.name for entry in (self.tmp / "my folder").iterdir()],
            ["data #1?mode=rw %41&x.db"],
        )

    def test_readonly_takes_the_path_as_a_str_and_as_a_path(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        for given in (str(path), path):
            with self.subTest(given=type(given).__name__):
                conn = self.open_readonly(given)
                self.assertEqual(conn.execute("SELECT count(*) FROM notes").fetchone()[0], 2)

    def test_readonly_uses_a_relative_path_as_given(self) -> None:
        make_database(self.tmp / "relative" / "store.db")
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(str(self.tmp))
        conn = self.open_readonly(Path("relative") / "store.db")
        self.assertEqual(conn.execute("SELECT count(*) FROM notes").fetchone()[0], 2)
        self.assertIsNone(open_database_readonly(Path("elsewhere") / "store.db"))

    def test_readonly_reads_what_open_wrote_at_the_same_path(self) -> None:
        path = self.tmp / "store.db"
        writer = self.open(path)
        writer.execute("CREATE TABLE made (a)")
        writer.execute("INSERT INTO made (a) VALUES (7)")
        writer.commit()
        reader = self.open_readonly(path)
        self.assertEqual(reader.execute("SELECT a FROM made").fetchone()["a"], 7)

    def test_readonly_fails_at_once_on_a_file_that_is_not_a_database(self) -> None:
        path = self.tmp / "notes.txt"
        path.write_bytes(b"not a database, just text\n" * 100)
        with self.assertRaises(sqlite3.DatabaseError):
            open_database_readonly(path)

    def test_readonly_fails_on_a_directory(self) -> None:
        with self.assertRaises(sqlite3.DatabaseError):
            open_database_readonly(self.tmp)

    def test_readonly_sets_no_pragma(self) -> None:
        path = self.tmp / "store.db"
        make_database(path)
        plain = self.plain(path)
        conn = self.open_readonly(path)
        for pragma in ("foreign_keys", "journal_mode", "user_version"):
            with self.subTest(pragma=pragma):
                self.assertEqual(
                    conn.execute(f"PRAGMA {pragma}").fetchone()[0],
                    plain.execute(f"PRAGMA {pragma}").fetchone()[0],
                )


if __name__ == "__main__":
    unittest.main()
