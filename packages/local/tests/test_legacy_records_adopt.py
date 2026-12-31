"""Opening the store on narratives' tables brings them to the aligned shape, no row lost.

(apt_local.records.open_store, apt_local.legacy_records.) Each test reads the
fixture database's rows before the store is opened and again after. A class
whose name ends ``WithForeignKeysOnTests`` runs its parent's tests on a
connection that enforces foreign keys.
"""
from __future__ import annotations

import sqlite3
import unittest
import uuid
from typing import Any, Dict, List
from unittest import mock

from apt_local import legacy_records, records
from apt_local.migrations import LEDGER_TABLE, MARKS_TABLE, Migration, apply_migrations, schema_version

import legacy_fixture as fixture
from support import (
    RECORDS_COLUMNS,
    T1,
    VERSIONS_COLUMNS,
    AdoptedTestCase,
    LegacyTestCase,
    all_rows,
    column_names,
    foreign_key_violations,
    schema_rows,
    table_definition,
    table_names,
    table_shape,
    user_version,
)

STORE_TABLES = ["record_links", "record_versions", "records"]

# The columns of `records` whose values the change keeps under the same name.
KEPT_RECORD_COLUMNS = [
    "project_id",
    "layer",
    "kind",
    "ref",
    "source_key",
    "title",
    "content",
    "content_hash",
    "size_bytes",
    "occurred_at",
    "changed_at",
    "origin_uri",
    "origin_rev",
    "collector",
    "seen_at",
    "updated_at",
]

# The columns of `record_versions` whose values the change keeps under the same name.
KEPT_VERSION_COLUMNS = ["version", "content", "content_hash", "title", "created_at"]

# A second narratives-style table that references records(id), one without a rowid
# (narratives' `fact_labels` and `label_calls` are such tables).
CREATE_ROWLESS_REFERENCING_TABLE = (
    "CREATE TABLE label_calls ("
    " source_id TEXT NOT NULL REFERENCES records(id),"
    " section INTEGER NOT NULL,"
    " PRIMARY KEY (source_id, section)"
    ") WITHOUT ROWID"
)


class RecordsRowsTests(AdoptedTestCase):
    def test_opening_the_store_applies_its_one_migration(self) -> None:
        self.assertEqual(self.applied, [1])

    def test_records_has_the_same_number_of_rows(self) -> None:
        self.assertEqual(len(self.before_records), len(fixture.LEGACY_RECORDS))
        self.assertEqual(len(self.after_records), len(self.before_records))
        self.assertEqual(sorted(self.after_records), sorted(self.before_records))

    def test_each_record_keeps_the_sixteen_values_that_keep_their_names(self) -> None:
        for key, before in self.before_records.items():
            after = self.after_records[key]
            for column in KEPT_RECORD_COLUMNS:
                with self.subTest(record=before["ref"], column=column):
                    self.assertEqual(after[column], before[column])

    def test_crlf_and_multi_byte_content_is_the_same_bytes(self) -> None:
        stored = self.conn.execute(
            "SELECT CAST(content AS BLOB) FROM records WHERE id = ?", (fixture.CRLF_ID,)
        ).fetchone()[0]
        self.assertEqual(stored, fixture.CRLF_CONTENT.encode("utf-8"))

    def test_each_records_frontmatter_is_its_old_meta_text(self) -> None:
        for key, before in self.before_records.items():
            with self.subTest(record=before["ref"]):
                self.assertEqual(self.after_records[key]["frontmatter"], before["meta"])

    def test_non_empty_meta_json_is_kept_character_for_character(self) -> None:
        self.assertEqual(
            self.after_records[(fixture.META_ID,)]["frontmatter"], fixture.META_JSON
        )

    def test_empty_meta_stays_an_empty_json_object(self) -> None:
        self.assertEqual(self.after_records[(fixture.LIVE_ID,)]["frontmatter"], "{}")

    def test_each_records_created_at_is_its_old_gathered_at(self) -> None:
        for key, before in self.before_records.items():
            with self.subTest(record=before["ref"]):
                self.assertEqual(self.after_records[key]["created_at"], before["gathered_at"])

    def test_a_deleted_at_that_was_an_empty_string_is_null(self) -> None:
        was_empty = [key for key, row in self.before_records.items() if row["deleted_at"] == ""]
        self.assertEqual(len(was_empty), 5)
        for key in was_empty:
            with self.subTest(record=self.before_records[key]["ref"]):
                self.assertIsNone(self.after_records[key]["deleted_at"])

    def test_no_record_is_left_with_an_empty_string_in_deleted_at(self) -> None:
        count = self.conn.execute("SELECT COUNT(*) FROM records WHERE deleted_at = ''").fetchone()[0]
        self.assertEqual(count, 0)

    def test_a_tombstoned_record_keeps_its_deleted_at(self) -> None:
        self.assertEqual(
            self.after_records[(fixture.TOMBSTONED_ID,)]["deleted_at"], fixture.TOMBSTONED_AT
        )

    def test_current_version_of_a_record_with_two_versions_is_2(self) -> None:
        self.assertEqual(self.after_records[(fixture.LIVE_ID,)]["current_version"], 2)

    def test_current_version_of_a_record_with_one_version_is_1(self) -> None:
        self.assertEqual(self.after_records[(fixture.META_ID,)]["current_version"], 1)
        self.assertEqual(self.after_records[(fixture.TOMBSTONED_ID,)]["current_version"], 1)

    def test_current_version_of_a_record_with_no_version_row_is_0(self) -> None:
        self.assertEqual(self.after_records[(fixture.NO_VERSION_ID,)]["current_version"], 0)

    def test_every_records_current_version_is_its_highest_legacy_version(self) -> None:
        # The highest version each record had, read from the legacy rows before
        # the open; a record with no version row has none, so its current_version is 0.
        highest: Dict[str, int] = {}
        for (record_id, version) in self.before_versions:
            highest[record_id] = max(highest.get(record_id, 0), version)
        every_id = sorted(record["id"] for record in fixture.LEGACY_RECORDS)
        self.assertEqual(sorted(key[0] for key in self.before_records), every_id)
        self.assertEqual(sorted(key[0] for key in self.after_records), every_id)
        for record_id in every_id:
            with self.subTest(record=record_id):
                self.assertEqual(
                    self.after_records[(record_id,)]["current_version"],
                    highest.get(record_id, 0),
                )

    def test_the_crlf_and_the_derived_records_current_version_is_1(self) -> None:
        self.assertEqual(self.after_records[(fixture.CRLF_ID,)]["current_version"], 1)
        self.assertEqual(self.after_records[(fixture.DERIVED_ID,)]["current_version"], 1)

    def test_every_record_is_private_and_draft(self) -> None:
        every_id = sorted(record["id"] for record in fixture.LEGACY_RECORDS)
        self.assertEqual(sorted(key[0] for key in self.after_records), every_id)
        for record_id in every_id:
            after = self.after_records[(record_id,)]
            with self.subTest(record=record_id):
                self.assertEqual(after["visibility"], "private")
                self.assertEqual(after["stage"], "draft")


class RecordsRowsWithForeignKeysOnTests(RecordsRowsTests):
    FOREIGN_KEYS = True


class VersionRowsTests(AdoptedTestCase):
    def test_record_versions_has_the_same_number_of_rows(self) -> None:
        self.assertEqual(len(self.before_versions), len(fixture.LEGACY_VERSIONS))
        self.assertEqual(len(self.after_versions), len(self.before_versions))

    def test_each_versions_document_id_is_its_old_record_id(self) -> None:
        # Both are keyed by (record, version): the same keys are the same pairs.
        self.assertEqual(sorted(self.after_versions), sorted(self.before_versions))

    def test_each_version_keeps_its_version_content_hash_title_and_created_at(self) -> None:
        for key, before in self.before_versions.items():
            after = self.after_versions[key]
            for column in KEPT_VERSION_COLUMNS:
                with self.subTest(version=key, column=column):
                    self.assertEqual(after[column], before[column])

    def test_each_versions_frontmatter_is_its_old_meta_text(self) -> None:
        for key, before in self.before_versions.items():
            with self.subTest(version=key):
                self.assertEqual(self.after_versions[key]["frontmatter"], before["meta"])
        self.assertEqual(
            self.after_versions[(fixture.LIVE_ID, 1)]["frontmatter"], fixture.VERSION_META_JSON
        )

    def test_each_versions_size_bytes_is_the_utf8_byte_count_of_its_content(self) -> None:
        for key, after in self.after_versions.items():
            with self.subTest(version=key):
                self.assertEqual(after["size_bytes"], len(after["content"].encode("utf-8")))

    def test_size_bytes_of_multi_byte_content_is_its_bytes_and_not_its_characters(self) -> None:
        after = self.after_versions[(fixture.CRLF_ID, 1)]
        self.assertEqual(after["size_bytes"], len(fixture.CRLF_CONTENT.encode("utf-8")))
        self.assertNotEqual(after["size_bytes"], len(fixture.CRLF_CONTENT))

    def test_a_versions_crlf_and_multi_byte_content_is_the_same_bytes(self) -> None:
        stored = self.conn.execute(
            "SELECT CAST(content AS BLOB) FROM record_versions WHERE document_id = ?",
            (fixture.CRLF_ID,),
        ).fetchone()[0]
        self.assertEqual(stored, fixture.CRLF_CONTENT.encode("utf-8"))

    def test_each_version_has_a_36_character_uuid_id(self) -> None:
        for key, after in self.after_versions.items():
            with self.subTest(version=key):
                self.assertEqual(len(after["id"]), 36)
                self.assertEqual(str(uuid.UUID(after["id"])), after["id"])

    def test_no_two_versions_share_an_id_and_none_has_a_records_id(self) -> None:
        ids = [after["id"] for after in self.after_versions.values()]
        self.assertEqual(len(set(ids)), len(ids))
        record_ids = {key[0] for key in self.after_records}
        self.assertEqual(set(ids) & record_ids, set())


class VersionRowsWithForeignKeysOnTests(VersionRowsTests):
    FOREIGN_KEYS = True


class LinkRowsTests(AdoptedTestCase):
    def test_record_links_has_the_same_rows_as_before(self) -> None:
        self.assertEqual(len(self.before_links), 1)
        self.assertEqual(all_rows(self.conn, "record_links", "derived_id, raw_id"), self.before_links)


class LinkRowsWithForeignKeysOnTests(LinkRowsTests):
    FOREIGN_KEYS = True


class AlignedShapeTests(AdoptedTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.new = self.open(self.tmp / "new.db")
        records.open_store(self.new)

    def test_the_columns_and_indexes_of_records_are_a_new_databases(self) -> None:
        self.assertEqual(table_shape(self.conn, "records"), table_shape(self.new, "records"))

    def test_the_columns_and_indexes_of_record_versions_are_a_new_databases(self) -> None:
        self.assertEqual(
            table_shape(self.conn, "record_versions"), table_shape(self.new, "record_versions")
        )

    def test_the_columns_and_indexes_of_record_links_are_a_new_databases(self) -> None:
        self.assertEqual(
            table_shape(self.conn, "record_links"), table_shape(self.new, "record_links")
        )

    def test_the_tables_have_exactly_the_aligned_columns(self) -> None:
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(column_names(self.conn, "record_versions"), VERSIONS_COLUMNS)
        self.assertEqual(
            column_names(self.conn, "record_links"), ["derived_id", "raw_id", "raw_hash"]
        )

    def test_no_legacy_column_name_remains(self) -> None:
        for table in STORE_TABLES:
            columns = column_names(self.conn, table)
            for name in ("meta", "gathered_at", "record_id"):
                with self.subTest(table=table, column=name):
                    self.assertNotIn(name, columns)

    def test_records_has_the_two_named_indexes(self) -> None:
        names = [row["name"] for row in self.conn.execute("PRAGMA index_list(records)")]
        self.assertIn("idx_records_project_kind", names)
        self.assertIn("idx_records_source_key", names)

    def test_a_second_record_for_a_project_kind_and_ref_is_still_refused(self) -> None:
        with self.assertRaises(sqlite3.IntegrityError):
            self.conn.execute(
                "INSERT INTO records (id, project_id, kind, ref, source_key, content_hash,"
                " seen_at, created_at, updated_at) VALUES ('other', ?, 'doc', 'notes/plan.md',"
                " 'key', 'hash', ?, ?, ?)",
                (fixture.PROJECT_ID, T1, T1, T1),
            )


class AlignedShapeWithForeignKeysOnTests(AlignedShapeTests):
    FOREIGN_KEYS = True


class RestOfTheFileTests(AdoptedTestCase):
    def test_the_referencing_table_keeps_its_rows(self) -> None:
        self.assertEqual(len(self.before_referencing), 1)
        self.assertEqual(all_rows(self.conn, fixture.REFERENCING_TABLE), self.before_referencing)

    def test_the_referencing_tables_definition_is_unchanged_and_names_records(self) -> None:
        definition = table_definition(self.conn, fixture.REFERENCING_TABLE)
        self.assertEqual(definition, self.before_definition)
        self.assertIn("REFERENCES records(id)", definition)

    def test_the_reference_resolves_to_the_table_named_records(self) -> None:
        keys = self.conn.execute(
            f"PRAGMA foreign_key_list({fixture.REFERENCING_TABLE})"
        ).fetchall()
        self.assertEqual([key["table"] for key in keys], ["records"])

    def test_the_referencing_row_still_finds_its_record(self) -> None:
        row = self.conn.execute(
            f"SELECT r.ref FROM {fixture.REFERENCING_TABLE} f JOIN records r ON r.id = f.source_id"
        ).fetchone()
        self.assertEqual(row["ref"], "notes/plan.md")

    def test_foreign_key_check_returns_no_row(self) -> None:
        self.assertEqual(foreign_key_violations(self.conn), [])

    def test_user_version_still_reads_9(self) -> None:
        self.assertEqual(user_version(self.conn), 9)

    def test_the_file_holds_the_store_the_ledger_the_marks_table_and_the_referencing_table_and_no_other(
        self,
    ) -> None:
        self.assertEqual(
            table_names(self.conn),
            sorted(STORE_TABLES + [LEDGER_TABLE, MARKS_TABLE, fixture.REFERENCING_TABLE]),
        )

    def test_the_referencing_tables_index_is_left_as_it_was(self) -> None:
        kept = [row for row in schema_rows(self.conn) if row[2] == fixture.REFERENCING_TABLE]
        self.assertIn("fact_runs_source", [row[1] for row in kept])

    def test_the_ledger_records_version_1_for_the_stores_namespace_alone(self) -> None:
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 1)
        namespaces = [
            row[0] for row in self.conn.execute(f"SELECT DISTINCT namespace FROM {LEDGER_TABLE}")
        ]
        self.assertEqual(namespaces, [records.NAMESPACE])

    def test_the_connection_is_left_with_no_transaction_open(self) -> None:
        self.assertFalse(self.conn.in_transaction)

    def test_the_connections_foreign_key_setting_is_as_it_was(self) -> None:
        enforced = self.conn.execute("PRAGMA foreign_keys").fetchone()[0]
        self.assertEqual(enforced, 1 if self.FOREIGN_KEYS else 0)
        self.assertEqual(self.conn.execute("PRAGMA defer_foreign_keys").fetchone()[0], 0)

    def test_another_connection_sees_the_change(self) -> None:
        other = self.connect()
        self.assertEqual(column_names(other, "records"), RECORDS_COLUMNS)
        self.assertEqual(len(all_rows(other, "records")), len(self.before_records))


class RestOfTheFileWithForeignKeysOnTests(RestOfTheFileTests):
    FOREIGN_KEYS = True

    def test_a_reference_to_a_missing_record_is_still_refused(self) -> None:
        with self.assertRaises(sqlite3.IntegrityError):
            self.conn.execute(
                f"INSERT INTO {fixture.REFERENCING_TABLE}"
                " (source_id, source_hash, rules, by, status, started_at)"
                " VALUES ('no-such-record', 'hash', 1, 'script', 'done', ?)",
                (T1,),
            )


class OtherTablesTests(AdoptedTestCase):
    """More in the file before the store is opened: two more tables and another namespace."""

    def prepare(self) -> None:
        self.conn.execute(CREATE_ROWLESS_REFERENCING_TABLE)
        self.conn.execute(
            "INSERT INTO label_calls VALUES (?, 1), (?, 2), (?, 1)",
            (fixture.LIVE_ID, fixture.LIVE_ID, fixture.CRLF_ID),
        )
        self.conn.execute("CREATE TABLE work_stats (project_id TEXT NOT NULL, day TEXT NOT NULL)")
        self.conn.execute("INSERT INTO work_stats VALUES ('p', '2025-11-01')")
        self.conn.commit()
        apply_migrations(
            self.conn,
            "another.tool",
            [Migration(1, lambda conn: conn.execute("CREATE TABLE another_tool (a)"))],
        )
        self.before_schema = [row for row in schema_rows(self.conn) if row[2] not in STORE_TABLES]
        self.before_label_calls = self.label_calls()

    def label_calls(self) -> List[Dict[str, Any]]:
        return all_rows(self.conn, "label_calls", "source_id, section")

    def test_a_referencing_table_without_a_rowid_keeps_its_rows(self) -> None:
        self.assertEqual(len(self.before_label_calls), 3)
        self.assertEqual(self.label_calls(), self.before_label_calls)

    def test_its_definition_still_names_records_and_every_reference_resolves(self) -> None:
        self.assertIn("REFERENCES records(id)", table_definition(self.conn, "label_calls"))
        self.assertEqual(foreign_key_violations(self.conn), [])

    def test_a_table_that_references_nothing_keeps_its_rows(self) -> None:
        self.assertEqual(
            all_rows(self.conn, "work_stats"), [{"project_id": "p", "day": "2025-11-01"}]
        )

    def test_every_other_table_and_index_is_defined_as_it_was(self) -> None:
        after = [row for row in schema_rows(self.conn) if row[2] not in STORE_TABLES]
        self.assertEqual(after, self.before_schema)

    def test_the_marks_table_another_namespace_left_is_kept_and_does_not_block_adopting(
        self,
    ) -> None:
        self.assertEqual(self.applied, [1])
        self.assertIn(MARKS_TABLE, table_names(self.conn))
        self.assertEqual(
            self.conn.execute(f"SELECT count(*) FROM {MARKS_TABLE}").fetchone()[0], 0
        )
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)

    def test_another_namespaces_version_is_left_as_it_was(self) -> None:
        self.assertEqual(schema_version(self.conn, "another.tool"), 1)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 1)


class OtherTablesWithForeignKeysOnTests(OtherTablesTests):
    FOREIGN_KEYS = True


class NarrativesReferencingTablesTests(AdoptedTestCase):
    """Narratives' four tables that reference records(id), as narratives defines them, are adopted.

    ``fact_runs`` is in the fixture; ``facts``, ``fact_labels`` and
    ``label_calls`` are added with a row each, one of them naming no record.
    """

    def prepare(self) -> None:
        self.conn.executescript(fixture.LEGACY_OTHER_REFERENCING_TABLES)
        self.conn.execute(
            "INSERT INTO facts (run_id, source_id, source_hash, seq, text, quote, how, fact_hash)"
            " VALUES (1, ?, 'h', 1, 'a fact', 'a quote', 'stated', 'fh')",
            (fixture.LIVE_ID,),
        )
        self.conn.execute(
            "INSERT INTO fact_labels (source_id, fact_hash, label, value, by, made_at)"
            " VALUES (?, 'fh', 'people', '[]', 'script', ?)",
            (fixture.LIVE_ID, T1),
        )
        self.conn.execute(
            "INSERT INTO label_calls (source_id, section, text_hash, prompt_hash, rules,"
            " doc_rules, lookups, status, made_at) VALUES (?, 1, 't', 'p', 1, 1, '', 'done', ?)",
            (fixture.CRLF_ID, T1),
        )
        self.conn.commit()
        self.before_violations = foreign_key_violations(self.conn)
        self.before_schema = self.other_schema()
        self.before_rows = self.other_rows()

    # Each added table, and the columns its rows are read in order of.
    ADDED = {
        "facts": "id",
        "fact_labels": "source_id, fact_hash, label",
        "label_calls": "source_id, section",
    }

    def other_schema(self) -> List[Any]:
        """The schema of every table but the store's three and the helper's ledger and marks table."""
        left_out = set(STORE_TABLES) | {LEDGER_TABLE, MARKS_TABLE}
        return [row for row in schema_rows(self.conn) if row[2] not in left_out]

    def other_rows(self) -> Dict[str, List[Dict[str, Any]]]:
        return {table: all_rows(self.conn, table, order) for table, order in self.ADDED.items()}

    def test_the_tables_are_adopted(self) -> None:
        self.assertEqual(self.applied, [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)

    def test_foreign_key_check_reports_nothing_it_did_not_report_before(self) -> None:
        self.assertEqual(foreign_key_violations(self.conn), self.before_violations)

    def test_every_reference_still_names_records(self) -> None:
        for table in ("fact_runs", "facts", "fact_labels", "label_calls"):
            parents = [row[2] for row in self.conn.execute(f"PRAGMA foreign_key_list({table})")]
            self.assertIn("records", parents, table)

    def test_their_rows_and_definitions_are_as_they_were(self) -> None:
        self.assertEqual(self.other_rows(), self.before_rows)
        self.assertEqual(self.other_schema(), self.before_schema)


class NarrativesReferencingTablesWithForeignKeysOnTests(NarrativesReferencingTablesTests):
    FOREIGN_KEYS = True


class EmptyLegacyTablesTests(AdoptedTestCase):
    def prepare(self) -> None:
        for table in (fixture.REFERENCING_TABLE, "record_links", "record_versions", "records"):
            self.conn.execute(f"DELETE FROM {table}")
        self.conn.commit()

    def test_tables_with_no_row_are_brought_to_the_aligned_shape(self) -> None:
        self.assertEqual(self.applied, [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(column_names(self.conn, "record_versions"), VERSIONS_COLUMNS)

    def test_they_stay_empty_and_take_a_first_record(self) -> None:
        for table in STORE_TABLES:
            with self.subTest(table=table):
                self.assertEqual(all_rows(self.conn, table), [])
        result = records.upsert(
            self.conn, project_id="p1", kind="doc", ref="a.md", content="one", now=T1
        )
        self.assertEqual(result, records.INSERTED)


class EmptyLegacyTablesWithForeignKeysOnTests(EmptyLegacyTablesTests):
    FOREIGN_KEYS = True


class ManyVersionsTests(AdoptedTestCase):
    HIGHEST = 40

    def prepare(self) -> None:
        for version in range(3, self.HIGHEST + 1):
            content = f"draft {version} \u00e9"
            self.conn.execute(
                "INSERT INTO record_versions (record_id, version, content, content_hash,"
                " created_at) VALUES (?, ?, ?, ?, ?)",
                (fixture.LIVE_ID, version, content, fixture.content_hash(content), fixture.G3),
            )
        self.conn.commit()

    def test_every_version_of_a_record_with_many_is_kept(self) -> None:
        kept = [key[1] for key in self.after_versions if key[0] == fixture.LIVE_ID]
        self.assertEqual(sorted(kept), list(range(1, self.HIGHEST + 1)))
        self.assertEqual(len(self.after_versions), len(self.before_versions))

    def test_current_version_is_the_highest_of_them(self) -> None:
        self.assertEqual(self.after_records[(fixture.LIVE_ID,)]["current_version"], self.HIGHEST)

    def test_each_of_them_has_its_own_id_and_its_byte_count(self) -> None:
        mine = [row for key, row in self.after_versions.items() if key[0] == fixture.LIVE_ID]
        self.assertEqual(len({row["id"] for row in mine}), self.HIGHEST)
        self.assertEqual(
            self.after_versions[(fixture.LIVE_ID, 3)]["size_bytes"], len("draft 3 \u00e9") + 1
        )


class TextThatIsNotUtf8Tests(LegacyTestCase):
    """Text that is bytes but not valid UTF-8, which SQLite holds as they are, is refused.

    The store's reads decode every text column, so such a row could never be
    returned: adopting refuses it, and the database is left as it was.
    """

    # "f", a byte that begins no UTF-8 character, "o".
    NOT_UTF8 = "CAST(X'66FF6F' AS TEXT)"

    def change(self, statement: str, *params: Any) -> None:
        self.conn.execute(statement, params)
        self.conn.commit()

    def rowid(self, table: str, where: str, *params: Any) -> int:
        return int(self.conn.execute(f"SELECT rowid FROM {table} WHERE {where}", params).fetchone()[0])

    def state(self) -> Dict[str, Any]:
        """``legacy_state``, read with the sqlite3 module decoding no text."""
        self.conn.text_factory = bytes
        try:
            return self.legacy_state()
        finally:
            self.conn.text_factory = str

    def assert_refused(self, *named: str) -> None:
        """open_store raises RecordTablesError naming each of ``named``, and nothing changes."""
        before = self.state()
        with self.assertRaises(records.RecordTablesError) as raised:
            records.open_store(self.conn)
        for text in named:
            self.assertIn(text, str(raised.exception))
        self.assertEqual(self.state(), before)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)
        self.assertFalse(self.conn.in_transaction)

    def add_version(self, version: int, content_sql: str) -> int:
        """A version row of the live record whose content is the SQL given; its rowid."""
        self.change(
            "INSERT INTO record_versions (record_id, version, content, content_hash, created_at)"
            f" VALUES (?, ?, {content_sql}, 'hash', ?)",
            fixture.LIVE_ID,
            version,
            fixture.G3,
        )
        return self.rowid("record_versions", "record_id = ? AND version = ?", fixture.LIVE_ID, version)

    def test_a_records_content_that_is_not_utf8_is_refused_and_nothing_changes(self) -> None:
        self.change(f"UPDATE records SET content = {self.NOT_UTF8} WHERE id = ?", fixture.LIVE_ID)
        rowid = self.rowid("records", "id = ?", fixture.LIVE_ID)
        self.assert_refused("records.content", f"rowid {rowid}")

    def test_a_versions_content_that_is_not_utf8_is_refused_and_nothing_changes(self) -> None:
        rowid = self.add_version(3, self.NOT_UTF8)
        self.assert_refused("record_versions.content", f"rowid {rowid}")

    def test_a_records_title_that_is_not_utf8_is_refused(self) -> None:
        self.change(f"UPDATE records SET title = {self.NOT_UTF8} WHERE id = ?", fixture.LIVE_ID)
        self.assert_refused("records.title")

    def test_a_versions_meta_that_is_not_utf8_is_refused(self) -> None:
        self.change(
            f"UPDATE record_versions SET meta = {self.NOT_UTF8} WHERE record_id = ? AND version = 1",
            fixture.LIVE_ID,
        )
        self.assert_refused("record_versions.meta")

    def test_a_links_hash_that_is_not_utf8_is_refused(self) -> None:
        self.change(f"UPDATE record_links SET raw_hash = {self.NOT_UTF8}")
        self.assert_refused("record_links.raw_hash")

    def test_a_refusal_names_five_rows_and_counts_the_rest(self) -> None:
        rowids = [self.add_version(version, self.NOT_UTF8) for version in range(3, 9)]
        self.assert_refused(
            "in 6 rows", "rowid " + ", ".join(str(rowid) for rowid in rowids[:5]) + " and 1 more"
        )

    def test_a_row_past_the_first_batch_read_is_found(self) -> None:
        for version in range(3, 703):
            self.add_version(version, "'fine'")
        rowid = self.add_version(703, self.NOT_UTF8)
        self.assert_refused("record_versions.content", f"rowid {rowid})")

    def test_once_the_text_is_put_right_the_next_open_adopts_the_tables(self) -> None:
        self.add_version(3, self.NOT_UTF8)
        with self.assertRaises(records.RecordTablesError):
            records.open_store(self.conn)
        self.change("UPDATE record_versions SET content = 'fo' WHERE version = 3")
        self.assertEqual(records.open_store(self.conn), [1])
        contents = [row["content"] for row in records.versions(self.conn, fixture.LIVE_ID)]
        self.assertIn("fo", contents)


class ReadsReturnEveryAdoptedRowTests(AdoptedTestCase):
    """After a normal adoption the store's own reads return every row it adopted."""

    def test_get_returns_every_adopted_record(self) -> None:
        got = records.get(self.conn, include_deleted=True)
        self.assertEqual(len(got), len(self.after_records))
        self.assertEqual({(row["id"],) for row in got}, set(self.after_records))

    def test_versions_returns_every_adopted_version_row(self) -> None:
        found = []
        for document_id in sorted({key[0] for key in self.after_versions}):
            for row in records.versions(self.conn, document_id):
                found.append((row["document_id"], row["version"]))
        self.assertEqual(len(found), len(self.after_versions))
        self.assertEqual(set(found), set(self.after_versions))


class HighestVersionIsNotTheCountTests(AdoptedTestCase):
    def prepare(self) -> None:
        self.conn.execute(
            "UPDATE record_versions SET version = 7 WHERE record_id = ? AND version = 2",
            (fixture.LIVE_ID,),
        )
        self.conn.commit()

    def test_current_version_is_the_highest_number_when_the_numbers_have_a_gap(self) -> None:
        self.assertEqual(self.after_records[(fixture.LIVE_ID,)]["current_version"], 7)


def deleting_rows_as_narratives_trims(conn: sqlite3.Connection) -> None:
    """Delete rows so both tables have gaps in their rowids, and commit.

    Narratives' trim deletes records by id (``DELETE FROM records WHERE id IN
    (...)``); here the second record goes (the tombstoned one, which no row
    of the referencing table names), and a version row of another record from
    the middle of ``record_versions``.
    """
    conn.execute("DELETE FROM records WHERE id IN (?)", (fixture.TOMBSTONED_ID,))
    conn.execute(
        "DELETE FROM record_versions WHERE record_id = ? AND version = 1", (fixture.META_ID,)
    )
    conn.commit()


def record_rowids(conn: sqlite3.Connection) -> List[Any]:
    return [tuple(row) for row in conn.execute("SELECT rowid, id FROM records ORDER BY rowid")]


def version_rowids(conn: sqlite3.Connection, record_column: str) -> List[Any]:
    rows = conn.execute(
        f"SELECT rowid, {record_column}, version FROM record_versions ORDER BY rowid"
    )
    return [tuple(row) for row in rows]


class RowidsAreKeptTests(AdoptedTestCase):
    """Every adopted row keeps the rowid it had, gaps included."""

    def prepare(self) -> None:
        deleting_rows_as_narratives_trims(self.conn)
        self.before_record_rowids = record_rowids(self.conn)
        self.before_version_rowids = version_rowids(self.conn, "record_id")

    def test_the_rows_deleted_left_gaps_in_both_tables(self) -> None:
        self.assertNotIn(2, [rowid for rowid, _id in self.before_record_rowids])
        self.assertNotIn(4, [row[0] for row in self.before_version_rowids])

    def test_each_record_keeps_its_rowid(self) -> None:
        self.assertEqual(self.applied, [1])
        self.assertEqual(record_rowids(self.conn), self.before_record_rowids)

    def test_each_version_row_keeps_its_rowid(self) -> None:
        self.assertEqual(version_rowids(self.conn, "document_id"), self.before_version_rowids)

    def test_a_record_inserted_after_adopting_takes_a_rowid_no_adopted_row_has(self) -> None:
        records.upsert(
            self.conn, project_id="p1", kind="doc", ref="new.md", content="new", now=T1
        )
        self.conn.commit()
        rowids = [rowid for rowid, _id in record_rowids(self.conn)]
        self.assertEqual(len(set(rowids)), len(self.before_record_rowids) + 1)


class RowidsAreKeptWithForeignKeysOnTests(RowidsAreKeptTests):
    FOREIGN_KEYS = True


class IndexKeyedByRowidTests(LegacyTestCase):
    """An index keyed by the rowids of ``records`` still matches it after adopting.

    The reviewer's reproduction: an FTS5 table whose content is ``records``
    and whose columns are ones adopting does not rename, built before the
    store is opened, with rows deleted first. Adopting refuses a virtual
    table that names ``records`` (``VirtualTableTests``), so that refusal is
    lifted here to show what the rebuild alone does to such an index.
    """

    def test_fts5_integrity_check_passes_after_adopting(self) -> None:
        deleting_rows_as_narratives_trims(self.conn)
        self.conn.execute(
            "CREATE VIRTUAL TABLE records_fts USING fts5("
            "title, content, content='records', content_rowid='rowid')"
        )
        self.conn.execute("INSERT INTO records_fts(records_fts) VALUES('rebuild')")
        self.conn.commit()
        with mock.patch.object(legacy_records, "_objects_naming", return_value=[]):
            self.assertEqual(records.open_store(self.conn), [1])
        # With a rank of 1, the check compares the index with the content table too.
        self.conn.execute("INSERT INTO records_fts(records_fts, rank) VALUES('integrity-check', 1)")
        found = self.conn.execute(
            "SELECT id FROM records WHERE rowid IN"
            " (SELECT rowid FROM records_fts WHERE records_fts MATCH 'summary')"
        ).fetchall()
        self.assertEqual([row[0] for row in found], [fixture.DERIVED_ID])


if __name__ == "__main__":
    unittest.main()
