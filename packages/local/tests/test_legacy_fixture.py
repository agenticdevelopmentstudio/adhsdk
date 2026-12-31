"""The fixture database is in narratives' shape (legacy_fixture.build_legacy_database)."""
from __future__ import annotations

import json
import sqlite3
import unittest
from typing import Any, Dict, List

from apt_local.migrations import LEDGER_TABLE

import legacy_fixture as fixture
from support import (
    TemporaryDirectoryTestCase,
    all_rows,
    column_names,
    foreign_key_violations,
    rows_by,
    table_names,
    user_version,
)

LEGACY_RECORDS_COLUMNS = [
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
    "meta",
    "occurred_at",
    "changed_at",
    "origin_uri",
    "origin_rev",
    "collector",
    "gathered_at",
    "seen_at",
    "updated_at",
    "deleted_at",
]

LEGACY_VERSIONS_COLUMNS = [
    "record_id",
    "version",
    "content",
    "content_hash",
    "title",
    "meta",
    "created_at",
]

LEGACY_LINKS_COLUMNS = ["derived_id", "raw_id", "raw_hash"]


class FixtureTestCase(TemporaryDirectoryTestCase):
    """A test case with ``self.conn`` on a fixture database nothing has opened a store on."""

    def setUp(self) -> None:
        super().setUp()
        self.path = fixture.build_legacy_database(self.tmp / "narratives.db")
        self.conn = self.open(self.path)

    def record(self, record_id: str) -> Dict[str, Any]:
        return rows_by(self.conn, "records", "id")[(record_id,)]

    def versions_of(self, record_id: str) -> List[Dict[str, Any]]:
        return [
            row
            for row in all_rows(self.conn, "record_versions", "record_id, version")
            if row["record_id"] == record_id
        ]

    def column(self, table: str, name: str) -> sqlite3.Row:
        """The ``PRAGMA table_info`` row of one column."""
        found = [row for row in self.conn.execute(f"PRAGMA table_info({table})") if row["name"] == name]
        self.assertEqual(len(found), 1, f"{table}.{name}")
        return found[0]


class FixtureTablesTests(FixtureTestCase):
    def test_records_has_narratives_twenty_columns_in_order(self) -> None:
        self.assertEqual(column_names(self.conn, "records"), LEGACY_RECORDS_COLUMNS)

    def test_record_versions_has_narratives_seven_columns_in_order(self) -> None:
        self.assertEqual(column_names(self.conn, "record_versions"), LEGACY_VERSIONS_COLUMNS)

    def test_record_links_has_narratives_three_columns_in_order(self) -> None:
        self.assertEqual(column_names(self.conn, "record_links"), LEGACY_LINKS_COLUMNS)

    def test_deleted_at_is_not_null_with_an_empty_string_default(self) -> None:
        column = self.column("records", "deleted_at")
        self.assertEqual(column["notnull"], 1)
        self.assertEqual(column["dflt_value"], "''")

    def test_record_versions_is_keyed_by_record_id_and_version_with_no_id_column(self) -> None:
        self.assertEqual(self.column("record_versions", "record_id")["pk"], 1)
        self.assertEqual(self.column("record_versions", "version")["pk"], 2)
        self.assertNotIn("id", column_names(self.conn, "record_versions"))

    def test_records_has_the_two_named_indexes(self) -> None:
        names = [row["name"] for row in self.conn.execute("PRAGMA index_list(records)")]
        self.assertIn("idx_records_project_kind", names)
        self.assertIn("idx_records_source_key", names)

    def test_the_two_indexes_are_on_project_and_kind_and_on_source_key(self) -> None:
        def indexed(name: str) -> List[str]:
            return [row["name"] for row in self.conn.execute(f"PRAGMA index_info({name})")]

        self.assertEqual(indexed("idx_records_project_kind"), ["project_id", "kind"])
        self.assertEqual(indexed("idx_records_source_key"), ["source_key"])

    def test_user_version_is_9(self) -> None:
        self.assertEqual(user_version(self.conn), 9)

    def test_the_store_has_never_been_opened_on_it(self) -> None:
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))

    def test_it_holds_the_three_record_tables_and_the_referencing_table_only(self) -> None:
        self.assertEqual(
            table_names(self.conn),
            sorted(["records", "record_versions", "record_links", fixture.REFERENCING_TABLE]),
        )


class FixtureReferencingTableTests(FixtureTestCase):
    def test_the_other_table_has_a_column_declared_as_a_reference_to_records_id(self) -> None:
        keys = self.conn.execute(
            f"PRAGMA foreign_key_list({fixture.REFERENCING_TABLE})"
        ).fetchall()
        self.assertEqual(
            [(key["table"], key["from"], key["to"]) for key in keys],
            [("records", "source_id", "id")],
        )

    def test_the_other_table_has_a_row_that_points_at_a_record(self) -> None:
        rows = all_rows(self.conn, fixture.REFERENCING_TABLE)
        self.assertEqual(len(rows), 1)
        self.assertEqual(self.record(rows[0]["source_id"])["id"], fixture.LIVE_ID)

    def test_every_reference_finds_its_record(self) -> None:
        self.assertEqual(foreign_key_violations(self.conn), [])


class FixtureRowsTests(FixtureTestCase):
    def test_it_holds_a_live_record_with_two_versions(self) -> None:
        self.assertEqual(self.record(fixture.LIVE_ID)["deleted_at"], "")
        found = self.versions_of(fixture.LIVE_ID)
        self.assertEqual([row["version"] for row in found], [1, 2])
        self.assertNotEqual(found[0]["content"], found[1]["content"])
        self.assertEqual(found[1]["content"], self.record(fixture.LIVE_ID)["content"])

    def test_it_holds_a_tombstoned_record_with_a_time_in_deleted_at(self) -> None:
        self.assertEqual(self.record(fixture.TOMBSTONED_ID)["deleted_at"], fixture.TOMBSTONED_AT)
        self.assertNotEqual(fixture.TOMBSTONED_AT, "")

    def test_a_live_record_has_an_empty_string_in_deleted_at(self) -> None:
        live = [row for row in all_rows(self.conn, "records") if row["deleted_at"] == ""]
        self.assertEqual(len(live), len(fixture.LEGACY_RECORDS) - 1)

    def test_it_holds_a_record_with_non_empty_meta_json(self) -> None:
        meta = json.loads(self.record(fixture.META_ID)["meta"])
        self.assertEqual(meta["author"], "Ada")
        self.assertEqual(meta["redactions"], 2)

    def test_it_holds_a_record_with_empty_meta(self) -> None:
        self.assertEqual(self.record(fixture.LIVE_ID)["meta"], "{}")

    def test_it_holds_content_with_crlf_line_endings_and_multi_byte_characters(self) -> None:
        stored = self.conn.execute(
            "SELECT CAST(content AS BLOB) FROM records WHERE id = ?", (fixture.CRLF_ID,)
        ).fetchone()[0]
        self.assertEqual(stored, fixture.CRLF_CONTENT.encode("utf-8"))
        self.assertIn(b"\r\n", stored)
        self.assertGreater(len(stored), len(fixture.CRLF_CONTENT))

    def test_each_record_has_the_hash_and_the_byte_count_of_its_content(self) -> None:
        for row in all_rows(self.conn, "records"):
            with self.subTest(record=row["ref"]):
                self.assertEqual(row["content_hash"], fixture.content_hash(row["content"]))
                self.assertEqual(row["size_bytes"], len(row["content"].encode("utf-8")))

    def test_it_holds_a_link_from_the_derived_record_to_the_live_one(self) -> None:
        links = all_rows(self.conn, "record_links")
        self.assertEqual(len(links), 1)
        self.assertEqual(links[0]["derived_id"], fixture.DERIVED_ID)
        self.assertEqual(links[0]["raw_id"], fixture.LIVE_ID)
        self.assertEqual(links[0]["raw_hash"], fixture.content_hash(fixture.LIVE_FIRST_CONTENT))

    def test_it_holds_a_record_with_no_version_row(self) -> None:
        self.assertEqual(self.record(fixture.NO_VERSION_ID)["id"], fixture.NO_VERSION_ID)
        self.assertEqual(self.versions_of(fixture.NO_VERSION_ID), [])

    def test_it_holds_the_rows_the_fixture_lists(self) -> None:
        self.assertEqual(all_rows(self.conn, "records"), fixture.LEGACY_RECORDS)
        self.assertEqual(all_rows(self.conn, "record_versions"), fixture.LEGACY_VERSIONS)
        self.assertEqual(all_rows(self.conn, "record_links"), fixture.LEGACY_LINKS)


class FixtureBuildTests(TemporaryDirectoryTestCase):
    def test_it_builds_the_database_at_the_path_given_and_returns_it(self) -> None:
        path = self.tmp / "sub" / "chosen.db"
        path.parent.mkdir()
        self.assertEqual(fixture.build_legacy_database(path), path)
        self.assertTrue(path.is_file())
        self.assertEqual([entry.name for entry in path.parent.iterdir()], ["chosen.db"])

    def test_two_databases_built_at_two_paths_do_not_share_rows(self) -> None:
        first = self.open(fixture.build_legacy_database(self.tmp / "first.db"))
        second = self.open(fixture.build_legacy_database(self.tmp / "second.db"))
        first.execute("DELETE FROM records")
        first.commit()
        self.assertEqual(all_rows(first, "records"), [])
        self.assertEqual(len(all_rows(second, "records")), len(fixture.LEGACY_RECORDS))

    def test_a_path_that_already_holds_a_file_is_refused_and_left_as_it_was(self) -> None:
        path = self.tmp / "taken.db"
        path.write_bytes(b"something else")
        with self.assertRaises(FileExistsError):
            fixture.build_legacy_database(path)
        self.assertEqual(path.read_bytes(), b"something else")


if __name__ == "__main__":
    unittest.main()
