"""The record store's tables on a new database (apt_local.records.open_store)."""
from __future__ import annotations

import sqlite3
import unittest
from typing import List

from apt_local import records
from apt_local.migrations import (
    LEDGER_TABLE,
    MARKS_TABLE,
    MigrationTransactionError,
    migration_history,
    schema_version,
)

from support import (
    RECORDS_COLUMNS,
    T1,
    T2,
    VERSIONS_COLUMNS,
    StoreTestCase,
    TemporaryDirectoryTestCase,
    column_names,
    table_names,
    user_version,
)

LINKS_COLUMNS = ["derived_id", "raw_id", "raw_hash"]

STORE_TABLES = ["record_links", "record_versions", "records"]

# What the backend fills itself, and its second way of saying a row is deleted.
BACKEND_FILLED = [
    "sync_version",
    "sync_stamped_at",
    "sync_txid",
    "ecosystem_id",
    "owner_kind",
    "owner_id",
    "author_kind",
    "author_id",
    "latest_version_id",
    "public_route",
    "is_deleted",
]

INSERT_VERSION = (
    "INSERT INTO record_versions (id, document_id, version, content, content_hash, created_at)"
    " VALUES (?, ?, ?, 'text', 'hash', ?)"
)

INSERT_RECORD = (
    "INSERT INTO records (id, project_id, kind, ref, source_key, content_hash, seen_at,"
    " created_at, updated_at) VALUES (?, ?, ?, ?, 'key', 'hash', ?, ?, ?)"
)


def index_columns(conn: sqlite3.Connection, table: str) -> List[List[str]]:
    """The column list of each index the table has."""
    found = []
    for index in conn.execute(f"PRAGMA index_list({table})").fetchall():
        info = conn.execute(f"PRAGMA index_info({index['name']})").fetchall()
        found.append([row["name"] for row in info])
    return found


class TableShapeTests(StoreTestCase):
    def test_records_has_exactly_the_aligned_columns(self) -> None:
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(len(RECORDS_COLUMNS), 23)

    def test_record_versions_has_exactly_the_aligned_columns(self) -> None:
        self.assertEqual(column_names(self.conn, "record_versions"), VERSIONS_COLUMNS)

    def test_record_links_has_exactly_its_three_columns(self) -> None:
        self.assertEqual(column_names(self.conn, "record_links"), LINKS_COLUMNS)

    def test_no_table_has_a_column_the_backend_fills_itself(self) -> None:
        for table in STORE_TABLES:
            columns = column_names(self.conn, table)
            for name in BACKEND_FILLED:
                with self.subTest(table=table, column=name):
                    self.assertNotIn(name, columns)

    def test_the_store_creates_its_three_tables_the_ledger_and_the_marks_table_and_no_other(
        self,
    ) -> None:
        self.assertEqual(table_names(self.conn), sorted([LEDGER_TABLE, MARKS_TABLE] + STORE_TABLES))


class UniquenessTests(StoreTestCase):
    def test_record_versions_refuses_a_second_row_for_a_document_and_version(self) -> None:
        self.conn.execute(INSERT_VERSION, ("v1", "doc-1", 1, T1))
        with self.assertRaises(sqlite3.IntegrityError):
            self.conn.execute(INSERT_VERSION, ("v2", "doc-1", 1, T1))

    def test_record_versions_takes_the_same_version_number_for_another_document(self) -> None:
        self.conn.execute(INSERT_VERSION, ("v1", "doc-1", 1, T1))
        self.conn.execute(INSERT_VERSION, ("v2", "doc-2", 1, T1))
        self.conn.execute(INSERT_VERSION, ("v3", "doc-1", 2, T1))
        self.assertEqual(self.count("record_versions"), 3)

    def test_record_links_refuses_a_second_row_for_a_derived_and_raw_pair(self) -> None:
        insert = "INSERT INTO record_links (derived_id, raw_id, raw_hash) VALUES (?, ?, ?)"
        self.conn.execute(insert, ("d", "r", "h1"))
        with self.assertRaises(sqlite3.IntegrityError):
            self.conn.execute(insert, ("d", "r", "h2"))

    def test_records_refuses_a_second_row_for_a_project_kind_and_ref(self) -> None:
        self.conn.execute(INSERT_RECORD, ("id-1", "p1", "doc", "a.md", T1, T1, T1))
        with self.assertRaises(sqlite3.IntegrityError):
            self.conn.execute(INSERT_RECORD, ("id-2", "p1", "doc", "a.md", T1, T1, T1))

    def test_records_takes_the_same_ref_for_another_project_or_kind(self) -> None:
        self.conn.execute(INSERT_RECORD, ("id-1", "p1", "doc", "a.md", T1, T1, T1))
        self.conn.execute(INSERT_RECORD, ("id-2", "p2", "doc", "a.md", T1, T1, T1))
        self.conn.execute(INSERT_RECORD, ("id-3", "p1", "memory", "a.md", T1, T1, T1))
        self.assertEqual(self.count("records"), 3)


class IndexTests(StoreTestCase):
    def test_records_has_an_index_on_project_and_kind(self) -> None:
        self.assertIn(["project_id", "kind"], index_columns(self.conn, "records"))

    def test_records_has_an_index_on_source_key(self) -> None:
        self.assertIn(["source_key"], index_columns(self.conn, "records"))

    def test_a_lookup_by_source_key_uses_its_index(self) -> None:
        plan = self.conn.execute(
            "EXPLAIN QUERY PLAN SELECT id FROM records WHERE source_key = ?", ("p1:doc:a.md",)
        ).fetchall()
        self.assertIn("idx_records_source_key", " ".join(str(row["detail"]) for row in plan))


class ColumnDefaultTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.conn.execute(INSERT_RECORD, ("id-1", "p1", "doc", "a.md", T1, T1, T1))
        self.row = self.conn.execute("SELECT * FROM records WHERE id = 'id-1'").fetchone()

    def test_visibility_defaults_to_private_and_stage_to_draft(self) -> None:
        self.assertEqual(self.row["visibility"], "private")
        self.assertEqual(self.row["stage"], "draft")

    def test_deleted_at_defaults_to_null(self) -> None:
        self.assertIsNone(self.row["deleted_at"])

    def test_frontmatter_defaults_to_an_empty_json_object(self) -> None:
        self.assertEqual(self.row["frontmatter"], "{}")

    def test_current_version_defaults_to_1(self) -> None:
        self.assertEqual(self.row["current_version"], 1)


class LedgerTests(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.path = self.tmp / "store.db"
        self.conn = self.open(self.path)

    def test_the_store_version_is_recorded_under_its_own_namespace(self) -> None:
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)
        applied = records.open_store(self.conn)
        self.assertEqual(applied, [1])
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), len(records.MIGRATIONS))
        self.assertEqual(schema_version(self.conn, "another.tool"), 0)
        namespaces = [
            row[0] for row in self.conn.execute(f"SELECT DISTINCT namespace FROM {LEDGER_TABLE}")
        ]
        self.assertEqual(namespaces, [records.NAMESPACE])

    def test_the_time_of_the_migration_comes_from_the_clock_given(self) -> None:
        records.open_store(self.conn, clock=lambda: T2)
        self.assertEqual(migration_history(self.conn, records.NAMESPACE), [(1, T2)])

    def test_user_version_stays_0_on_a_new_database(self) -> None:
        self.assertEqual(user_version(self.conn), 0)
        records.open_store(self.conn)
        self.assertEqual(user_version(self.conn), 0)

    def test_user_version_set_to_9_stays_9(self) -> None:
        self.conn.execute("PRAGMA user_version = 9")
        records.open_store(self.conn)
        self.assertEqual(user_version(self.conn), 9)

    def test_a_second_open_applies_nothing_and_keeps_the_records(self) -> None:
        records.open_store(self.conn)
        records.upsert(self.conn, project_id="p1", kind="doc", ref="a.md", content="one", now=T1)
        self.conn.commit()
        self.assertEqual(records.open_store(self.conn), [])
        self.assertEqual([row["ref"] for row in records.get(self.conn)], ["a.md"])
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 1)

    def test_a_second_connection_opens_the_store_the_first_made(self) -> None:
        records.open_store(self.conn)
        records.upsert(self.conn, project_id="p1", kind="doc", ref="a.md", content="one", now=T1)
        self.conn.commit()
        other = self.open(self.path)
        self.assertEqual(records.open_store(other), [])
        self.assertEqual([row["content"] for row in records.get(other)], ["one"])

    def test_the_tables_are_there_for_a_connection_that_never_committed(self) -> None:
        records.open_store(self.conn)
        self.conn.rollback()
        self.conn.close()
        other = self.open(self.path)
        self.assertEqual(table_names(other), sorted([LEDGER_TABLE, MARKS_TABLE] + STORE_TABLES))

    def test_a_connection_with_a_transaction_open_is_refused(self) -> None:
        self.conn.execute("CREATE TABLE other_tool (a)")
        self.conn.execute("INSERT INTO other_tool VALUES (1)")
        self.assertTrue(self.conn.in_transaction)
        with self.assertRaises(MigrationTransactionError):
            records.open_store(self.conn)
        self.assertNotIn("records", table_names(self.conn))

    def test_another_tools_table_in_the_file_is_left_as_it_was(self) -> None:
        self.conn.execute("CREATE TABLE other_tool (a)")
        self.conn.execute("INSERT INTO other_tool VALUES (1)")
        self.conn.commit()
        records.open_store(self.conn)
        self.assertEqual(self.conn.execute("SELECT a FROM other_tool").fetchone()[0], 1)


if __name__ == "__main__":
    unittest.main()
