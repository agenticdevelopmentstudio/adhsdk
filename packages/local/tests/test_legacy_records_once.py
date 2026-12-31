"""The change to narratives' tables happens once, and a failure leaves them as they were.

(apt_local.records.open_store, apt_local.legacy_records.) A failure is
injected by replacing one of the module's steps for the length of one
``open_store``; the steps themselves are not changed.
"""
from __future__ import annotations

import sqlite3
import unittest
import uuid
from typing import Any, Callable, Dict, List
from unittest import mock

from apt_local import legacy_records, records
from apt_local.migrations import (
    LEDGER_TABLE,
    MigrationError,
    migration_history,
    schema_version,
)

import legacy_fixture as fixture
from support import (
    RECORDS_COLUMNS,
    STORE_TABLES_BY_KEY,
    T1,
    T2,
    AdoptedTestCase,
    LegacyTestCase,
    TemporaryDirectoryTestCase,
    all_rows,
    column_names,
    foreign_key_violations,
    table_names,
    user_version,
)

# Where the change is made to fail.
BEFORE_ANYTHING = "before any table is rebuilt"
AFTER_RECORDS = "after records is rebuilt"
IN_VERSIONS = "partway through record_versions"
AFTER_VERSIONS = "after record_versions is rebuilt"
RECORDING = "while the version is recorded"


class Injected(Exception):
    """The failure a test injects."""


def _then_fail(step: Callable[[sqlite3.Connection], None], point: str) -> Callable[..., None]:
    """The step, followed by the injected failure."""

    def run(conn: sqlite3.Connection) -> None:
        step(conn)
        raise Injected(point)

    return run


def open_store_failing(conn: sqlite3.Connection, point: str) -> None:
    """``records.open_store(conn)``, made to raise ``Injected`` at the point."""
    if point == BEFORE_ANYTHING:
        with mock.patch.object(legacy_records, "_rebuild_records", side_effect=Injected(point)):
            records.open_store(conn)
    elif point == AFTER_RECORDS:
        step = _then_fail(legacy_records._rebuild_records, point)
        with mock.patch.object(legacy_records, "_rebuild_records", step):
            records.open_store(conn)
    elif point == IN_VERSIONS:
        # Two version rows get an id, and the third does not.
        ids = [str(uuid.uuid4()), str(uuid.uuid4()), Injected(point)]
        with mock.patch.object(legacy_records, "_new_version_id", side_effect=ids):
            records.open_store(conn)
    elif point == AFTER_VERSIONS:
        step = _then_fail(legacy_records._rebuild_record_versions, point)
        with mock.patch.object(legacy_records, "_rebuild_record_versions", step):
            records.open_store(conn)
    elif point == RECORDING:
        # The helper reads the clock after the migration ran, for its ledger row.
        records.open_store(conn, clock=mock.Mock(side_effect=Injected(point)))
    else:
        raise ValueError(f"no such point: {point}")


def store_rows(conn: sqlite3.Connection) -> Dict[str, List[Dict[str, Any]]]:
    """The rows of the store's three tables, each in the order of its key."""
    return {
        "records": all_rows(conn, "records", "id"),
        "record_versions": all_rows(conn, "record_versions", "document_id, version"),
        "record_links": all_rows(conn, "record_links", "derived_id, raw_id"),
    }


def without_version_ids(rows: Dict[str, List[Dict[str, Any]]]) -> Dict[str, List[Dict[str, Any]]]:
    """``store_rows`` with each version row's ``id`` left out: it is random in every run."""
    out = dict(rows)
    out["record_versions"] = [
        {name: value for name, value in row.items() if name != "id"}
        for row in rows["record_versions"]
    ]
    return out


class SecondOpenTests(AdoptedTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.after_first = store_rows(self.conn)
        self.history = migration_history(self.conn, records.NAMESPACE)

    def test_a_second_open_applies_nothing(self) -> None:
        self.assertEqual(records.open_store(self.conn), [])

    def test_a_second_open_leaves_the_rows_of_the_three_tables_as_they_were(self) -> None:
        records.open_store(self.conn)
        self.assertEqual(store_rows(self.conn), self.after_first)

    def test_a_second_open_gives_no_version_another_id_and_adds_none(self) -> None:
        ids = [row["id"] for row in self.after_first["record_versions"]]
        records.open_store(self.conn)
        again = store_rows(self.conn)["record_versions"]
        self.assertEqual([row["id"] for row in again], ids)
        self.assertEqual(len(again), len(fixture.LEGACY_VERSIONS))

    def test_a_second_open_leaves_the_recorded_version_and_its_time(self) -> None:
        records.open_store(self.conn, clock=lambda: T2)
        self.assertEqual(migration_history(self.conn, records.NAMESPACE), self.history)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 1)

    def test_a_second_open_does_not_run_the_change_again(self) -> None:
        with mock.patch.object(legacy_records, "adopt") as adopt:
            with mock.patch.object(legacy_records, "find_earlier_tables") as find:
                records.open_store(self.conn)
        adopt.assert_not_called()
        find.assert_not_called()

    def test_a_second_open_from_another_connection_changes_nothing(self) -> None:
        other = self.connect()
        self.assertEqual(records.open_store(other), [])
        self.assertEqual(store_rows(other), self.after_first)

    def test_a_third_open_after_a_write_keeps_the_write(self) -> None:
        records.upsert(
            self.conn, project_id=fixture.PROJECT_ID, kind="doc", ref="new.md", content="new", now=T1
        )
        self.conn.commit()
        self.assertEqual(records.open_store(self.conn), [])
        self.assertEqual(len(all_rows(self.conn, "records")), len(fixture.LEGACY_RECORDS) + 1)


class SecondOpenWithForeignKeysOnTests(SecondOpenTests):
    FOREIGN_KEYS = True


class NewDatabaseTests(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.conn = self.open(self.tmp / "new.db")

    def test_a_new_database_is_not_run_through_the_change(self) -> None:
        with mock.patch.object(legacy_records, "adopt") as adopt:
            self.assertEqual(records.open_store(self.conn), [1])
        adopt.assert_not_called()
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)

    def test_a_database_the_store_created_is_not_looked_at_again(self) -> None:
        records.open_store(self.conn)
        records.upsert(self.conn, project_id="p1", kind="doc", ref="a.md", content="one", now=T1)
        self.conn.commit()
        before = store_rows(self.conn)
        with mock.patch.object(legacy_records, "adopt") as adopt:
            with mock.patch.object(legacy_records, "find_earlier_tables") as find:
                self.assertEqual(records.open_store(self.conn), [])
        adopt.assert_not_called()
        find.assert_not_called()
        self.assertEqual(store_rows(self.conn), before)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 1)

    def test_a_new_database_and_an_adopted_one_are_at_the_same_version(self) -> None:
        records.open_store(self.conn)
        adopted = self.open(fixture.build_legacy_database(self.tmp / "narratives.db"))
        records.open_store(adopted)
        self.assertEqual(
            schema_version(adopted, records.NAMESPACE),
            schema_version(self.conn, records.NAMESPACE),
        )


class ChangeFailingAfterRecordsTests(LegacyTestCase):
    """The change fails once ``records`` is rebuilt; subclasses fail it at other points."""

    POINT = AFTER_RECORDS

    def setUp(self) -> None:
        super().setUp()
        self.before = self.legacy_state()
        with self.assertRaises(Injected) as raised:
            open_store_failing(self.conn, self.POINT)
        self.error = raised.exception

    def test_the_failure_reaches_the_caller(self) -> None:
        self.assertEqual(str(self.error), self.POINT)

    def test_the_three_tables_have_the_rows_they_had(self) -> None:
        after = self.legacy_state()
        for table in STORE_TABLES_BY_KEY:
            with self.subTest(table=table):
                self.assertEqual(after[table], self.before[table])
        self.assertEqual(len(after["records"]), len(fixture.LEGACY_RECORDS))
        self.assertEqual(len(after["record_versions"]), len(fixture.LEGACY_VERSIONS))

    def test_the_three_tables_have_their_legacy_columns(self) -> None:
        self.assertIn("meta", column_names(self.conn, "records"))
        self.assertIn("gathered_at", column_names(self.conn, "records"))
        self.assertNotIn("frontmatter", column_names(self.conn, "records"))
        self.assertIn("record_id", column_names(self.conn, "record_versions"))
        self.assertNotIn("document_id", column_names(self.conn, "record_versions"))

    def test_every_table_and_index_is_defined_as_it_was(self) -> None:
        self.assertEqual(self.legacy_state()["schema"], self.before["schema"])

    def test_the_stores_namespace_has_no_recorded_version(self) -> None:
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)
        self.assertEqual(migration_history(self.conn, records.NAMESPACE), [])
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))

    def test_the_referencing_table_has_the_rows_it_had_and_still_resolves(self) -> None:
        after = self.legacy_state()
        self.assertEqual(after[fixture.REFERENCING_TABLE], self.before[fixture.REFERENCING_TABLE])
        self.assertEqual(foreign_key_violations(self.conn), [])

    def test_user_version_still_reads_9(self) -> None:
        self.assertEqual(user_version(self.conn), 9)

    def test_no_table_made_along_the_way_is_left(self) -> None:
        self.assertEqual(
            table_names(self.conn),
            sorted(list(STORE_TABLES_BY_KEY) + [fixture.REFERENCING_TABLE]),
        )
        temporary = self.conn.execute("SELECT COUNT(*) FROM sqlite_temp_master").fetchone()[0]
        self.assertEqual(temporary, 0)

    def test_the_connection_is_left_with_no_transaction_open(self) -> None:
        self.assertFalse(self.conn.in_transaction)

    def test_another_connection_sees_the_database_as_it_was(self) -> None:
        other = self.connect()
        self.assertEqual(all_rows(other, "records"), self.before["records"])
        self.assertEqual(schema_version(other, records.NAMESPACE), 0)

    def test_the_next_open_completes_the_change(self) -> None:
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 1)
        self.assertEqual(foreign_key_violations(self.conn), [])
        self.assertEqual(user_version(self.conn), 9)

    def test_the_next_open_ends_where_a_run_with_no_failure_ends(self) -> None:
        clean = self.open(fixture.build_legacy_database(self.tmp / "clean.db"))
        records.open_store(clean)
        records.open_store(self.conn)
        self.assertEqual(
            without_version_ids(store_rows(self.conn)), without_version_ids(store_rows(clean))
        )
        ids = [row["id"] for row in store_rows(self.conn)["record_versions"]]
        self.assertEqual(len(set(ids)), len(fixture.LEGACY_VERSIONS))

    def test_the_next_open_from_another_connection_completes_the_change(self) -> None:
        other = self.connect()
        self.assertEqual(records.open_store(other), [1])
        self.assertEqual(len(all_rows(other, "records")), len(fixture.LEGACY_RECORDS))


class ChangeFailingAfterRecordsWithForeignKeysOnTests(ChangeFailingAfterRecordsTests):
    FOREIGN_KEYS = True


class ChangeFailingBeforeAnythingTests(ChangeFailingAfterRecordsTests):
    POINT = BEFORE_ANYTHING


class ChangeFailingInVersionsTests(ChangeFailingAfterRecordsTests):
    POINT = IN_VERSIONS


class ChangeFailingInVersionsWithForeignKeysOnTests(ChangeFailingAfterRecordsTests):
    POINT = IN_VERSIONS
    FOREIGN_KEYS = True


class ChangeFailingAfterVersionsTests(ChangeFailingAfterRecordsTests):
    POINT = AFTER_VERSIONS


class ChangeFailingWhileRecordingTests(ChangeFailingAfterRecordsTests):
    POINT = RECORDING


class ChangeFailingWhileRecordingWithForeignKeysOnTests(ChangeFailingAfterRecordsTests):
    POINT = RECORDING
    FOREIGN_KEYS = True


class RowTheAlignedTableCannotHoldTests(LegacyTestCase):
    """A real failure, no step replaced: the legacy ``records`` allows a null ``id``."""

    def setUp(self) -> None:
        super().setUp()
        self.conn.execute("UPDATE records SET id = NULL WHERE id = ?", (fixture.NO_VERSION_ID,))
        self.conn.commit()
        self.before = self.legacy_state()

    def test_the_change_fails_with_sqlites_error_and_changes_nothing(self) -> None:
        with self.assertRaises(sqlite3.IntegrityError):
            records.open_store(self.conn)
        self.assertEqual(self.legacy_state(), self.before)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_once_the_row_is_put_right_the_next_open_completes_the_change(self) -> None:
        with self.assertRaises(sqlite3.IntegrityError):
            records.open_store(self.conn)
        self.conn.execute("UPDATE records SET id = ? WHERE id IS NULL", (fixture.NO_VERSION_ID,))
        self.conn.commit()
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(len(all_rows(self.conn, "records")), len(fixture.LEGACY_RECORDS))


class RefusedTablesTests(LegacyTestCase):
    """Record tables the store can neither create nor adopt are refused and left alone."""

    def assert_refused(self, *named: str) -> None:
        """open_store raises RecordTablesError naming each of ``named``, and nothing changes."""
        before = self.legacy_state_or_none()
        with self.assertRaises(records.RecordTablesError) as raised:
            records.open_store(self.conn)
        for text in named:
            self.assertIn(text, str(raised.exception))
        self.assertEqual(self.legacy_state_or_none(), before)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)
        self.assertFalse(self.conn.in_transaction)

    def legacy_state_or_none(self) -> Any:
        """The schema and, where the tables are all there, the rows too."""
        present = set(table_names(self.conn))
        if set(STORE_TABLES_BY_KEY) <= present:
            return self.legacy_state()
        return [tuple(row) for row in self.conn.execute("SELECT * FROM sqlite_master")]

    def change(self, *statements: str) -> None:
        for statement in statements:
            self.conn.execute(statement)
        self.conn.commit()

    def test_the_error_is_a_migration_error_of_the_helper(self) -> None:
        self.assertTrue(issubclass(records.RecordTablesError, MigrationError))
        self.assertIs(records.RecordTablesError, legacy_records.RecordTablesError)

    def test_a_records_table_with_a_column_narratives_does_not_have_is_refused(self) -> None:
        self.change("ALTER TABLE records ADD COLUMN extra TEXT")
        self.assert_refused("records", "extra")

    def test_a_record_versions_table_lacking_a_column_is_refused(self) -> None:
        self.change(
            "DROP TABLE record_versions",
            "CREATE TABLE record_versions (record_id TEXT NOT NULL, version INTEGER NOT NULL,"
            " content TEXT NOT NULL, PRIMARY KEY (record_id, version))",
        )
        self.assert_refused("record_versions")

    def test_one_of_the_three_tables_missing_is_refused(self) -> None:
        self.change("DROP TABLE record_links")
        self.assert_refused("record_links")

    def test_a_trigger_on_records_is_refused(self) -> None:
        self.change("CREATE TRIGGER note_insert AFTER INSERT ON records BEGIN SELECT 1; END")
        self.assert_refused("trigger", "note_insert")

    def test_an_index_of_another_tools_on_record_versions_is_refused(self) -> None:
        self.change("CREATE INDEX versions_by_time ON record_versions (created_at)")
        self.assert_refused("index", "versions_by_time")

    def test_a_unique_index_with_the_name_of_narratives_index_is_refused(self) -> None:
        self.change(
            "DROP INDEX idx_records_source_key",
            "CREATE UNIQUE INDEX idx_records_source_key ON records(source_key, title)",
        )
        self.assert_refused("index", "idx_records_source_key")

    def test_an_index_with_narratives_name_on_other_columns_is_refused(self) -> None:
        self.change(
            "DROP INDEX idx_records_project_kind",
            "CREATE INDEX idx_records_project_kind ON records(kind, project_id)",
        )
        self.assert_refused("index", "idx_records_project_kind")

    def test_narratives_index_written_with_other_spacing_and_case_is_adopted(self) -> None:
        self.change(
            "DROP INDEX idx_records_source_key",
            "create index idx_records_source_key on records ( source_key )",
        )
        self.assertEqual(records.open_store(self.conn), [1])

    def test_a_view_that_reads_the_renamed_columns_of_records_is_refused(self) -> None:
        self.change("CREATE VIEW record_dates AS SELECT id, meta, gathered_at FROM records")
        self.assert_refused("view", "record_dates", "records")

    def test_a_view_that_names_record_versions_in_another_case_is_refused(self) -> None:
        self.change('CREATE VIEW version_list AS SELECT * FROM "Record_Versions"')
        self.assert_refused("view", "version_list", "record_versions")

    def test_a_trigger_on_another_table_that_writes_records_is_refused(self) -> None:
        self.change(
            f"CREATE TRIGGER touch_record AFTER INSERT ON {fixture.REFERENCING_TABLE}"
            " BEGIN UPDATE records SET meta = '{}' WHERE id = NEW.source_id; END"
        )
        self.assert_refused("trigger", "touch_record", "records")

    def test_a_view_that_names_only_another_table_beginning_with_records_is_adopted(
        self,
    ) -> None:
        self.change(
            "CREATE TABLE records_archive (a TEXT)",
            "CREATE VIEW archive AS SELECT a FROM records_archive",
        )
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)

    def test_a_table_with_the_name_of_a_working_copy_is_refused(self) -> None:
        self.change("CREATE TABLE apt_local_legacy_records (a)")
        self.assert_refused("apt_local_legacy_records")


class DatabaseInAnotherTextEncodingTests(TemporaryDirectoryTestCase):
    def test_narratives_tables_in_a_utf16_database_are_refused_and_left_as_they_were(
        self,
    ) -> None:
        path = self.tmp / "utf16.db"
        build = sqlite3.connect(str(path))
        build.execute("PRAGMA encoding = 'UTF-16le'")
        build.executescript(fixture.LEGACY_RECORD_TABLES)
        build.commit()
        build.close()
        conn = self.open(path)
        before = [tuple(row) for row in conn.execute("SELECT * FROM sqlite_master")]
        with self.assertRaises(records.RecordTablesError) as raised:
            records.open_store(conn)
        self.assertIn("UTF-16le", str(raised.exception))
        self.assertEqual([tuple(row) for row in conn.execute("SELECT * FROM sqlite_master")], before)
        self.assertEqual(schema_version(conn, records.NAMESPACE), 0)


class AlignedTablesWithNoRecordedVersionTests(TemporaryDirectoryTestCase):
    def test_the_stores_own_tables_with_their_ledger_row_gone_are_refused(self) -> None:
        conn = self.open(self.tmp / "store.db")
        records.open_store(conn)
        records.upsert(conn, project_id="p1", kind="doc", ref="a.md", content="one", now=T1)
        conn.execute(f"DELETE FROM {LEDGER_TABLE}")
        conn.commit()
        with self.assertRaises(records.RecordTablesError):
            records.open_store(conn)
        self.assertEqual(column_names(conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(len(all_rows(conn, "records")), 1)


class RowChangingReferenceTestCase(LegacyTestCase):
    """Another table whose reference to ``records`` deletes its own rows with the record."""

    def setUp(self) -> None:
        super().setUp()
        self.conn.execute(
            "CREATE TABLE notes (record_id TEXT REFERENCES records(id) ON DELETE CASCADE, body TEXT)"
        )
        self.conn.execute("INSERT INTO notes VALUES (?, 'kept')", (fixture.LIVE_ID,))
        self.conn.commit()

    def notes(self) -> List[Dict[str, Any]]:
        return all_rows(self.conn, "notes")


class RowChangingReferenceTests(RowChangingReferenceTestCase):
    def test_with_enforcement_off_the_tables_are_adopted_and_its_rows_kept(self) -> None:
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(self.notes(), [{"record_id": fixture.LIVE_ID, "body": "kept"}])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)


class RowChangingReferenceWithForeignKeysOnTests(RowChangingReferenceTestCase):
    FOREIGN_KEYS = True

    def test_with_enforcement_on_the_change_is_refused_and_its_rows_kept(self) -> None:
        with self.assertRaises(records.RecordTablesError) as raised:
            records.open_store(self.conn)
        self.assertIn("notes", str(raised.exception))
        self.assertIn("CASCADE", str(raised.exception))
        self.assertEqual(self.notes(), [{"record_id": fixture.LIVE_ID, "body": "kept"}])
        self.assertIn("meta", column_names(self.conn, "records"))
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)



class FileUnchangedTestCase(LegacyTestCase):
    """A refusal is checked against the database file's bytes, which must not change."""

    def change(self, *statements: str) -> None:
        """Run the statements on a connection that enforces no foreign key, and commit."""
        build = sqlite3.connect(str(self.path))
        try:
            for statement in statements:
                build.execute(statement)
            build.commit()
        finally:
            build.close()

    def assert_refused(self, *named: str) -> None:
        """open_store raises RecordTablesError naming each of ``named``; the file is as it was."""
        before = self.path.read_bytes()
        with self.assertRaises(records.RecordTablesError) as raised:
            records.open_store(self.conn)
        for text in named:
            self.assertIn(text, str(raised.exception))
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(self.path.read_bytes(), before)
        self.assertEqual(schema_version(self.conn, records.NAMESPACE), 0)


class ForeignKeyTheRebuildBreaksTests(FileUnchangedTestCase):
    """A foreign key the rebuilt tables would leave without its parent key is refused."""

    def test_a_key_naming_record_versions_record_id_and_version_is_refused(self) -> None:
        self.change(
            "CREATE TABLE notes (rid TEXT, v INTEGER,"
            " FOREIGN KEY(rid, v) REFERENCES record_versions(record_id, version))",
            f"INSERT INTO notes VALUES ('{fixture.LIVE_ID}', 1)",
        )
        self.assert_refused("notes", "record_versions(record_id, version)")

    def test_a_bare_reference_to_record_versions_is_refused(self) -> None:
        self.change(
            "CREATE TABLE notes (rid TEXT, v INTEGER,"
            " FOREIGN KEY(rid, v) REFERENCES record_versions)",
            f"INSERT INTO notes VALUES ('{fixture.LIVE_ID}', 2)",
        )
        self.assert_refused("notes", "record_versions (its primary key)")

    def test_a_reference_to_record_versions_in_another_case_is_refused(self) -> None:
        self.change(
            "CREATE TABLE notes (rid TEXT, v INTEGER,"
            " FOREIGN KEY(rid, v) REFERENCES Record_Versions(record_id, version))"
        )
        self.assert_refused("notes", "record_versions")

    def test_a_reference_to_records_source_key_is_refused(self) -> None:
        self.change(
            "CREATE TABLE notes (sk TEXT REFERENCES records(source_key))",
            "INSERT INTO notes VALUES ('legacy-project:doc:plan.md')",
        )
        self.assert_refused("notes", "records(source_key)")

    def test_a_reference_to_records_naming_id_with_another_column_is_refused(self) -> None:
        self.change(
            "CREATE TABLE notes (a TEXT, b TEXT, FOREIGN KEY(a, b) REFERENCES records(id, kind))"
        )
        self.assert_refused("notes", "records(id, kind)")

    def test_a_bare_reference_to_records_is_adopted(self) -> None:
        self.change(
            "CREATE TABLE notes (rid TEXT REFERENCES records)",
            f"INSERT INTO notes VALUES ('{fixture.LIVE_ID}')",
        )
        before = foreign_key_violations(self.conn)
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(foreign_key_violations(self.conn), before)
        self.assertEqual(all_rows(self.conn, "notes"), [{"rid": fixture.LIVE_ID}])

    def test_a_reference_to_records_id_in_another_case_is_adopted(self) -> None:
        self.change("CREATE TABLE notes (rid TEXT REFERENCES Records(ID))")
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(foreign_key_violations(self.conn), [])


class ForeignKeyTheRebuildBreaksWithForeignKeysOnTests(ForeignKeyTheRebuildBreaksTests):
    FOREIGN_KEYS = True


class GeneratedColumnTests(FileUnchangedTestCase):
    """An earlier table with a generated column is refused: the rebuild would drop it."""

    def test_a_virtual_generated_column_on_records_is_refused(self) -> None:
        self.change(
            "ALTER TABLE records ADD COLUMN up TEXT GENERATED ALWAYS AS (upper(title)) VIRTUAL"
        )
        self.assert_refused("records", "up TEXT GENERATED ALWAYS AS")

    def test_a_stored_generated_column_on_record_versions_is_refused(self) -> None:
        self.change(
            "CREATE TABLE versions_aside AS SELECT * FROM record_versions",
            "DROP TABLE record_versions",
            "CREATE TABLE record_versions ("
            " record_id TEXT NOT NULL, version INTEGER NOT NULL,"
            " content TEXT NOT NULL, content_hash TEXT NOT NULL,"
            " title TEXT NOT NULL DEFAULT '', meta TEXT NOT NULL DEFAULT '{}',"
            " created_at TEXT NOT NULL,"
            " chars INTEGER GENERATED ALWAYS AS (length(content)) STORED,"
            " PRIMARY KEY(record_id, version))",
            "INSERT INTO record_versions"
            " (record_id, version, content, content_hash, title, meta, created_at)"
            " SELECT record_id, version, content, content_hash, title, meta, created_at"
            " FROM versions_aside",
            "DROP TABLE versions_aside",
        )
        self.assert_refused("record_versions", "chars INTEGER GENERATED ALWAYS AS")

    def test_a_generated_column_with_an_earlier_columns_name_is_refused(self) -> None:
        self.change(
            "DROP TABLE record_links",
            "CREATE TABLE record_links ("
            " derived_id TEXT NOT NULL, raw_id TEXT NOT NULL,"
            " raw_hash TEXT GENERATED ALWAYS AS (derived_id || raw_id) VIRTUAL,"
            " PRIMARY KEY(derived_id, raw_id))",
            f"INSERT INTO record_links (derived_id, raw_id)"
            f" VALUES ('{fixture.DERIVED_ID}', '{fixture.LIVE_ID}')",
        )
        self.assert_refused("record_links", "raw_hash TEXT GENERATED ALWAYS AS")


class GeneratedColumnWithForeignKeysOnTests(GeneratedColumnTests):
    FOREIGN_KEYS = True


class WithoutRowidTableTests(FileUnchangedTestCase):
    """An earlier table declared WITHOUT ROWID, with exactly the earlier columns, is refused."""

    def make_links_rowless(self) -> None:
        self.change(
            "CREATE TABLE links_aside AS SELECT * FROM record_links",
            "DROP TABLE record_links",
            "CREATE TABLE record_links ("
            " derived_id TEXT NOT NULL, raw_id TEXT NOT NULL, raw_hash TEXT NOT NULL,"
            " PRIMARY KEY(derived_id, raw_id)) WITHOUT ROWID",
            "INSERT INTO record_links SELECT * FROM links_aside",
            "DROP TABLE links_aside",
        )

    def test_record_links_without_a_rowid_is_refused_and_the_file_unchanged(self) -> None:
        self.make_links_rowless()
        self.assert_refused("record_links", "WITHOUT ROWID")

    def test_the_clause_in_lower_case_is_refused_too(self) -> None:
        self.change(
            "CREATE TABLE links_aside AS SELECT * FROM record_links",
            "DROP TABLE record_links",
            "create table record_links ("
            " derived_id TEXT NOT NULL, raw_id TEXT NOT NULL, raw_hash TEXT NOT NULL,"
            " primary key(derived_id, raw_id)) without   rowid",
            "INSERT INTO record_links SELECT * FROM links_aside",
            "DROP TABLE links_aside",
        )
        self.assert_refused("record_links", "without rowid")

    def test_a_default_that_spells_the_clause_is_refused_as_another_definition(self) -> None:
        self.change(
            "CREATE TABLE links_aside AS SELECT * FROM record_links",
            "DROP TABLE record_links",
            "CREATE TABLE record_links ("
            " derived_id TEXT NOT NULL, raw_id TEXT NOT NULL,"
            " raw_hash TEXT NOT NULL DEFAULT 'WITHOUT ROWID',"
            " PRIMARY KEY(derived_id, raw_id))",
            "INSERT INTO record_links SELECT * FROM links_aside",
            "DROP TABLE links_aside",
        )
        self.assert_refused("record_links", "DEFAULT 'WITHOUT ROWID'")


class WithoutRowidTableWithForeignKeysOnTests(WithoutRowidTableTests):
    FOREIGN_KEYS = True


# Narratives' three record tables and two indexes in the one database the
# store is to adopt, as its `sqlite_master` holds them, character for
# character: the name and the `sql` of each.
LIVE_DEFINITIONS = {
    "records": """CREATE TABLE records (
  id           TEXT PRIMARY KEY,
  project_id   TEXT NOT NULL DEFAULT '',
  layer        TEXT NOT NULL DEFAULT 'raw',
  kind         TEXT NOT NULL,
  ref          TEXT NOT NULL DEFAULT '',
  source_key   TEXT NOT NULL,
  title        TEXT NOT NULL DEFAULT '',
  content      TEXT NOT NULL DEFAULT '',
  content_hash TEXT NOT NULL,
  size_bytes   INTEGER NOT NULL DEFAULT 0,
  meta         TEXT NOT NULL DEFAULT '{}',
  occurred_at  TEXT NOT NULL DEFAULT '',
  changed_at   TEXT NOT NULL DEFAULT '',
  origin_uri   TEXT NOT NULL DEFAULT '',
  origin_rev   TEXT NOT NULL DEFAULT '',
  collector    TEXT NOT NULL DEFAULT '',
  gathered_at  TEXT NOT NULL,
  seen_at      TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_at   TEXT NOT NULL DEFAULT '',
  UNIQUE(project_id, kind, ref)
)""",
    "record_versions": """CREATE TABLE record_versions (
  record_id TEXT NOT NULL, version INTEGER NOT NULL,
  content TEXT NOT NULL, content_hash TEXT NOT NULL,
  title TEXT NOT NULL DEFAULT '', meta TEXT NOT NULL DEFAULT '{}', created_at TEXT NOT NULL,
  PRIMARY KEY(record_id, version)
)""",
    "record_links": """CREATE TABLE record_links (
  derived_id TEXT NOT NULL, raw_id TEXT NOT NULL, raw_hash TEXT NOT NULL,
  PRIMARY KEY(derived_id, raw_id)
)""",
    "idx_records_project_kind": "CREATE INDEX idx_records_project_kind ON records(project_id, kind)",
    "idx_records_source_key": "CREATE INDEX idx_records_source_key ON records(source_key)",
}


def stored_definitions(conn: sqlite3.Connection) -> Dict[str, str]:
    """The name and the ``sql`` of each object on the three tables that has its own ``sql``."""
    return {
        row[0]: row[2]
        for row in conn.execute("SELECT name, tbl_name, sql FROM sqlite_master WHERE sql IS NOT NULL")
        if row[1].casefold() in legacy_records.EARLIER_TABLES
    }


class NarrativesDefinitionsTests(TemporaryDirectoryTestCase):
    """The definitions adopting accepts are those of the live database and of the fixture."""

    def live_database(self) -> sqlite3.Connection:
        conn = self.open(self.tmp / "live.db")
        for statement in LIVE_DEFINITIONS.values():
            conn.execute(statement)
        conn.commit()
        return conn

    def test_a_database_made_from_the_live_definitions_holds_them_as_they_are(self) -> None:
        self.assertEqual(stored_definitions(self.live_database()), LIVE_DEFINITIONS)

    def test_the_live_definitions_pass_the_gate_and_are_adopted(self) -> None:
        conn = self.live_database()
        self.assertTrue(legacy_records.find_earlier_tables(conn))
        self.assertEqual(records.open_store(conn), [1])
        self.assertEqual(column_names(conn, "records"), RECORDS_COLUMNS)

    def test_each_live_definition_normalizes_to_the_accepted_one(self) -> None:
        self.assertEqual(sorted(LIVE_DEFINITIONS), sorted(legacy_records.NARRATIVES_SCHEMA))
        for name, sql in LIVE_DEFINITIONS.items():
            with self.subTest(name=name):
                self.assertEqual(
                    legacy_records._normalized_sql(sql),
                    legacy_records._normalized_sql(legacy_records.NARRATIVES_SCHEMA[name][2]),
                )

    def test_each_of_the_fixtures_statements_normalizes_to_the_accepted_one(self) -> None:
        conn = self.open(fixture.build_legacy_database(self.tmp / "fixture.db"))
        stored = stored_definitions(conn)
        self.assertEqual(sorted(stored), sorted(legacy_records.NARRATIVES_SCHEMA))
        for name, sql in stored.items():
            with self.subTest(name=name):
                self.assertEqual(
                    legacy_records._normalized_sql(sql),
                    legacy_records._normalized_sql(legacy_records.NARRATIVES_SCHEMA[name][2]),
                )


class EarlierTableDefinedOtherwiseTests(FileUnchangedTestCase):
    """A table, or an object on one, that is not as narratives defines it is refused at the gate."""

    def redefine(self, table: str, create: str, *after: str) -> None:
        """Make ``table`` again with the ``create`` statement, its rows kept, then run ``after``."""
        self.change(
            f"CREATE TABLE aside AS SELECT * FROM {table}",
            f"DROP TABLE {table}",
            create,
            f"INSERT INTO {table} SELECT * FROM aside",
            "DROP TABLE aside",
            *after,
        )

    def records_in_another_case(self, *after: str) -> None:
        create = LIVE_DEFINITIONS["records"].replace("CREATE TABLE records", "CREATE TABLE Records")
        self.redefine("records", create, *after)

    def test_record_links_with_a_foreign_key_to_record_versions_is_refused(self) -> None:
        self.redefine(
            "record_links",
            "CREATE TABLE record_links ("
            " derived_id TEXT NOT NULL, raw_id TEXT NOT NULL, raw_hash TEXT NOT NULL,"
            " PRIMARY KEY(derived_id, raw_id),"
            " FOREIGN KEY (raw_id, raw_hash) REFERENCES record_versions(record_id, version))",
        )
        self.assert_refused("record_links", "REFERENCES record_versions(record_id, version)")

    def test_records_in_another_case_with_another_index_is_refused(self) -> None:
        self.records_in_another_case("CREATE INDEX my_title ON Records(title)")
        self.assert_refused("index", "my_title")

    def test_records_in_another_case_with_narratives_indexes_is_adopted(self) -> None:
        self.records_in_another_case(
            LIVE_DEFINITIONS["idx_records_project_kind"], LIVE_DEFINITIONS["idx_records_source_key"]
        )
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(len(all_rows(self.conn, "records")), len(fixture.LEGACY_RECORDS))
        self.assertEqual(foreign_key_violations(self.conn), [])

    def test_a_definition_with_a_comment_is_refused(self) -> None:
        create = LIVE_DEFINITIONS["record_links"].replace(
            "PRIMARY KEY", "-- the store's own shape\n  PRIMARY KEY"
        )
        self.redefine("record_links", create)
        self.assert_refused("record_links", "the store's own shape")


class EarlierTableDefinedOtherwiseWithForeignKeysOnTests(EarlierTableDefinedOtherwiseTests):
    FOREIGN_KEYS = True


class NameTheRebuildCreatesTests(FileUnchangedTestCase):
    """A schema object of any type already holding a name the rebuild creates is refused."""

    def test_an_index_on_another_table_named_like_a_working_copy_is_refused(self) -> None:
        self.change(
            "CREATE TABLE other (x)",
            "CREATE INDEX apt_local_legacy_record_versions ON other (x)",
        )
        self.assert_refused("index", "apt_local_legacy_record_versions")

    def test_an_index_on_another_table_named_like_a_rebuilt_index_is_refused(self) -> None:
        self.change(
            "DROP INDEX idx_records_source_key",
            "CREATE TABLE other (x)",
            "CREATE INDEX idx_records_source_key ON other (x)",
        )
        self.assert_refused("index", "idx_records_source_key", "other")

    def test_a_trigger_named_like_a_working_copy_is_refused(self) -> None:
        self.change(
            "CREATE TABLE other (x)",
            "CREATE TRIGGER apt_local_legacy_records AFTER INSERT ON other BEGIN SELECT 1; END",
        )
        self.assert_refused("trigger", "apt_local_legacy_records")

    def test_a_working_copys_name_in_another_letter_case_is_refused(self) -> None:
        self.change("CREATE TABLE APT_LOCAL_LEGACY_RECORDS (a)")
        self.assert_refused("table", "APT_LOCAL_LEGACY_RECORDS")

    def test_every_clash_is_named(self) -> None:
        self.change(
            "CREATE TABLE apt_local_legacy_records (a)",
            "CREATE VIEW apt_local_legacy_record_versions AS SELECT 1",
        )
        self.assert_refused("apt_local_legacy_records", "view apt_local_legacy_record_versions")

    def test_narratives_tables_with_their_own_two_indexes_are_adopted(self) -> None:
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)


class NameTheRebuildCreatesWithForeignKeysOnTests(NameTheRebuildCreatesTests):
    FOREIGN_KEYS = True


# Narratives' three FTS5 tables in the one database the store is to adopt, as
# its `sqlite_master` holds them, character for character: the name and the
# `sql` of each. They name no table of the store's.
LIVE_VIRTUAL_TABLES = {
    "text_index": (
        "CREATE VIRTUAL TABLE text_index USING fts5(record_id UNINDEXED, kind UNINDEXED, body)"
    ),
    "text_index_sources": (
        "CREATE VIRTUAL TABLE text_index_sources USING fts5(record_id UNINDEXED, kind UNINDEXED, hash UNINDEXED, body)"
    ),
    "text_index_facts": (
        "CREATE VIRTUAL TABLE text_index_facts USING fts5(fact_id UNINDEXED, record_id UNINDEXED, kind UNINDEXED, doc_kind UNINDEXED, fact_date UNINDEXED, hash UNINDEXED, body, people, projects, reworded)"
    ),
}


class VirtualTableTests(FileUnchangedTestCase):
    """A virtual table whose statement names records or record_versions is refused."""

    def fts5_schema(self) -> List[Any]:
        """The schema rows of narratives' FTS5 tables and of the tables each keeps its data in."""
        rows = self.conn.execute("SELECT type, name, tbl_name, sql FROM sqlite_master ORDER BY name")
        return [tuple(row) for row in rows if row[1].startswith("text_index")]

    def test_an_fts5_table_whose_content_is_records_is_refused(self) -> None:
        self.change(
            "CREATE VIRTUAL TABLE records_fts USING fts5("
            "title, meta, content='records', content_rowid='rowid')",
            "INSERT INTO records_fts(records_fts) VALUES('rebuild')",
        )
        self.assert_refused("virtual table records_fts", "records")

    def test_an_fts5_table_whose_content_is_record_versions_is_refused(self) -> None:
        self.change(
            "CREATE VIRTUAL TABLE version_fts USING fts5("
            "title, content, content='Record_Versions', content_rowid='rowid')",
            "INSERT INTO version_fts(version_fts) VALUES('rebuild')",
        )
        self.assert_refused("virtual table version_fts", "record_versions")

    def test_the_statement_in_lower_case_with_other_spacing_is_refused_too(self) -> None:
        self.change(
            "create   virtual\n table notes_fts using fts5(title, content='records')",
        )
        self.assert_refused("virtual table notes_fts", "records")

    def test_narratives_three_fts5_tables_are_adopted_and_left_as_they_were(self) -> None:
        self.change(
            *LIVE_VIRTUAL_TABLES.values(),
            "INSERT INTO text_index (record_id, kind, body)"
            f" VALUES ('{fixture.LIVE_ID}', 'doc', 'second draft')",
        )
        before = self.fts5_schema()
        self.assertEqual(
            {row[1]: row[3] for row in before if row[1] in LIVE_VIRTUAL_TABLES},
            LIVE_VIRTUAL_TABLES,
        )
        self.assertEqual(records.open_store(self.conn), [1])
        self.assertEqual(column_names(self.conn, "records"), RECORDS_COLUMNS)
        self.assertEqual(self.fts5_schema(), before)
        found = self.conn.execute(
            "SELECT record_id FROM text_index WHERE text_index MATCH 'draft'"
        ).fetchall()
        self.assertEqual([row[0] for row in found], [fixture.LIVE_ID])

    def test_an_fts5_table_of_its_own_content_named_after_records_is_adopted(self) -> None:
        self.change(
            "CREATE VIRTUAL TABLE records_search USING fts5(title, body)",
            "INSERT INTO records_search (title, body) VALUES ('Plan', 'second draft')",
        )
        shadows = [
            row[0]
            for row in self.conn.execute(
                "SELECT name FROM sqlite_master WHERE name LIKE 'records_search_%' ORDER BY name"
            )
        ]
        self.assertEqual(
            shadows,
            ["records_search_config", "records_search_content", "records_search_data",
             "records_search_docsize", "records_search_idx"],
        )
        self.assertEqual(records.open_store(self.conn), [1])
        self.conn.execute(
            "INSERT INTO records_search(records_search, rank) VALUES('integrity-check', 1)"
        )


class VirtualTableWithForeignKeysOnTests(VirtualTableTests):
    FOREIGN_KEYS = True


if __name__ == "__main__":
    unittest.main()
