"""Numbered migrations per namespace (apt_local.migrations)."""
from __future__ import annotations

import sqlite3
import threading
import unittest
from pathlib import Path
from typing import Callable, Dict, List
from unittest import mock

from apt_local import migrations as migrations_module
from apt_local.database import open_database
from apt_local.migrations import (
    LEDGER_TABLE,
    MARKS_TABLE,
    Migration,
    MigrationListError,
    MigrationTransactionError,
    SchemaTooNewError,
    migration_history,
    schema_version,
)
from apt_local.migrations import apply_migrations as helpers_apply_migrations

from support import TemporaryDirectoryTestCase, failing, recording, table_names, user_version

MAY_STILL_BE_OPEN = "may still be open"


def apply_migrations(conn: sqlite3.Connection, namespace, migrations, **kwargs) -> List[int]:
    """``apply_migrations``, checking on every call in this module that a
    ``MigrationTransactionError`` says its transaction may still be open when,
    and only when, the helper left one open: never with no transaction open,
    and always when a connection that had none before has one after."""
    had_one = conn.in_transaction
    try:
        return helpers_apply_migrations(conn, namespace, migrations, **kwargs)
    except MigrationTransactionError as err:
        says_open = MAY_STILL_BE_OPEN in str(err)
        if says_open and not conn.in_transaction:
            raise AssertionError(f"says a transaction may be open, with none open: {err}") from err
        if not had_one and conn.in_transaction and not says_open:
            raise AssertionError(f"leaves a transaction open without saying so: {err}") from err
        raise


def creating(log: List[int], *numbers: int) -> List[Migration]:
    """Migrations that each create the table ``step_<number>`` and log their number."""
    return [recording(n, log, [f"CREATE TABLE step_{n} (a)"]) for n in numbers]


def ledger_row_count(conn: sqlite3.Connection) -> int:
    """Every row of the ledger table."""
    return int(conn.execute(f"SELECT count(*) FROM {LEDGER_TABLE}").fetchone()[0])


def ledger_rows(conn: sqlite3.Connection) -> List[tuple]:
    rows = conn.execute(
        f"SELECT namespace, version, applied_at FROM {LEDGER_TABLE} ORDER BY namespace, version"
    )
    return [tuple(row) for row in rows]


def mark_count(conn: sqlite3.Connection) -> int:
    """The marks in the marks table, 0 when the table is absent."""
    if MARKS_TABLE not in table_names(conn):
        return 0
    return int(conn.execute(f"SELECT count(*) FROM {MARKS_TABLE}").fetchone()[0])


class MigrationTestCase(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.path: Path = self.tmp / "store.db"
        self.conn = self.open(self.path)
        self.log: List[int] = []


class ApplyInOrderTests(MigrationTestCase):
    def test_a_new_database_has_1_2_3_applied_in_that_order(self) -> None:
        applied = apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        self.assertEqual(self.log, [1, 2, 3])
        self.assertEqual(applied, [1, 2, 3])
        self.assertEqual(table_names(self.conn), [MARKS_TABLE, LEDGER_TABLE, "step_1", "step_2", "step_3"])

    def test_the_recorded_version_is_3_after_1_2_3(self) -> None:
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        self.assertEqual(schema_version(self.conn, "alpha"), 3)
        self.assertEqual([number for number, _ in migration_history(self.conn, "alpha")], [1, 2, 3])

    def test_the_ledger_is_a_table_in_the_same_file(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        self.conn.close()
        self.assertEqual([entry.name for entry in self.tmp.iterdir()], ["store.db"])
        other = self.plain(self.path)
        rows = other.execute(f"SELECT namespace, version FROM {LEDGER_TABLE} ORDER BY version")
        self.assertEqual(rows.fetchall(), [("alpha", 1), ("alpha", 2), ("alpha", 3)])

    def test_migrations_given_out_of_order_are_applied_by_number(self) -> None:
        applied = apply_migrations(self.conn, "alpha", creating(self.log, 3, 1, 2))
        self.assertEqual(self.log, [1, 2, 3])
        self.assertEqual(applied, [1, 2, 3])
        self.assertEqual(schema_version(self.conn, "alpha"), 3)

    def test_applying_the_same_migrations_again_runs_none(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        again: List[int] = []
        applied = apply_migrations(self.conn, "alpha", creating(again, 1, 2, 3))
        self.assertEqual(again, [])
        self.assertEqual(applied, [])
        self.assertEqual(schema_version(self.conn, "alpha"), 3)

    def test_applying_again_leaves_the_ledger_rows_as_they_were(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3), clock=lambda: "first")
        before = ledger_rows(self.conn)
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3), clock=lambda: "second")
        self.assertEqual(ledger_rows(self.conn), before)
        self.assertEqual(len(before), 3)

    def test_adding_migration_4_runs_only_migration_4(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        later: List[int] = []
        applied = apply_migrations(self.conn, "alpha", creating(later, 1, 2, 3, 4))
        self.assertEqual(later, [4])
        self.assertEqual(applied, [4])
        self.assertEqual(schema_version(self.conn, "alpha"), 4)

    def test_an_empty_list_applies_nothing_and_creates_nothing(self) -> None:
        self.assertEqual(apply_migrations(self.conn, "alpha", []), [])
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(table_names(self.conn), [])

    def test_a_database_with_no_ledger_table_gets_one(self) -> None:
        self.conn.execute("CREATE TABLE theirs (id INTEGER PRIMARY KEY)")
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))
        apply_migrations(self.conn, "alpha", creating(self.log, 1))
        self.assertIn(LEDGER_TABLE, table_names(self.conn))
        self.assertEqual(schema_version(self.conn, "alpha"), 1)

    def test_reading_a_version_creates_no_ledger_table(self) -> None:
        before = self.path.read_bytes()
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(table_names(self.conn), [])
        self.assertEqual(self.path.read_bytes(), before)

    def test_tables_the_helper_does_not_own_are_untouched(self) -> None:
        self.conn.execute("CREATE TABLE theirs (id INTEGER PRIMARY KEY, body TEXT)")
        self.conn.execute("INSERT INTO theirs (id, body) VALUES (1, 'kept'), (2, 'also kept')")
        self.conn.commit()
        definition = self.conn.execute(
            "SELECT sql FROM sqlite_master WHERE name = 'theirs'"
        ).fetchone()[0]
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        self.assertEqual(
            self.conn.execute("SELECT sql FROM sqlite_master WHERE name = 'theirs'").fetchone()[0],
            definition,
        )
        rows = self.conn.execute("SELECT id, body FROM theirs ORDER BY id").fetchall()
        self.assertEqual([tuple(row) for row in rows], [(1, "kept"), (2, "also kept")])

    def test_a_read_only_connection_reads_a_namespaces_version(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        reader = self.open_readonly(self.path)
        self.assertEqual(schema_version(reader, "alpha"), 2)
        self.assertEqual(schema_version(reader, "beta"), 0)


class NamespaceTests(MigrationTestCase):
    def test_two_namespaces_in_one_file_hold_different_versions(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        beta = [recording(n, self.log, [f"CREATE TABLE beta_{n} (a)"]) for n in range(1, 6)]
        apply_migrations(self.conn, "beta", beta)
        self.assertEqual(schema_version(self.conn, "alpha"), 2)
        self.assertEqual(schema_version(self.conn, "beta"), 5)

    def test_one_namespaces_new_migration_leaves_the_others_version(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2), clock=lambda: "early")
        beta = [recording(n, self.log, [f"CREATE TABLE beta_{n} (a)"]) for n in range(1, 6)]
        apply_migrations(self.conn, "beta", beta, clock=lambda: "early")
        beta_rows = migration_history(self.conn, "beta")
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3), clock=lambda: "late")
        self.assertEqual(schema_version(self.conn, "alpha"), 3)
        self.assertEqual(schema_version(self.conn, "beta"), 5)
        self.assertEqual(migration_history(self.conn, "beta"), beta_rows)

    def test_two_namespaces_use_the_same_numbers_independently(self) -> None:
        alpha_log: List[int] = []
        beta_log: List[int] = []
        apply_migrations(self.conn, "alpha", creating(alpha_log, 1, 2))
        beta = [recording(n, beta_log, [f"CREATE TABLE beta_{n} (a)"]) for n in (1, 2)]
        applied = apply_migrations(self.conn, "beta", beta)
        self.assertEqual(alpha_log, [1, 2])
        self.assertEqual(beta_log, [1, 2])
        self.assertEqual(applied, [1, 2])
        self.assertEqual(
            [(namespace, version) for namespace, version, _ in ledger_rows(self.conn)],
            [("alpha", 1), ("alpha", 2), ("beta", 1), ("beta", 2)],
        )

    def test_three_namespaces_applied_in_turns_keep_their_own_versions(self) -> None:
        def step(namespace: str, *numbers: int):
            return [
                recording(n, self.log, [f"CREATE TABLE {namespace}_{n} (a)"]) for n in numbers
            ]

        apply_migrations(self.conn, "alpha", step("alpha", 1))
        apply_migrations(self.conn, "beta", step("beta", 1, 2))
        apply_migrations(self.conn, "gamma", step("gamma", 1))
        apply_migrations(self.conn, "alpha", step("alpha", 1, 2, 3))
        apply_migrations(self.conn, "gamma", step("gamma", 1, 2, 3, 4))
        apply_migrations(self.conn, "beta", step("beta", 1, 2))
        self.assertEqual(self.log, [1, 1, 2, 1, 2, 3, 2, 3, 4])
        self.assertEqual(schema_version(self.conn, "alpha"), 3)
        self.assertEqual(schema_version(self.conn, "beta"), 2)
        self.assertEqual(schema_version(self.conn, "gamma"), 4)

    def test_a_namespace_with_unusual_characters_is_stored_and_read_back_exactly(self) -> None:
        namespace = "weird name: 'quoted' \"x\" % _ 日本/é\n;--"
        apply_migrations(self.conn, namespace, creating(self.log, 1, 2))
        self.assertEqual(schema_version(self.conn, namespace), 2)
        self.assertEqual(schema_version(self.conn, namespace.upper()), 0)
        self.assertEqual(schema_version(self.conn, "weird name"), 0)
        self.assertEqual(
            [stored for stored, _, _ in ledger_rows(self.conn)], [namespace, namespace]
        )

    def test_the_ledger_is_made_once_and_used_by_a_second_connection(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        definition = self.conn.execute(
            "SELECT sql FROM sqlite_master WHERE name = ?", (LEDGER_TABLE,)
        ).fetchone()[0]
        self.conn.close()
        second = self.open(self.path)
        later: List[int] = []
        self.assertEqual(apply_migrations(second, "alpha", creating(later, 1, 2, 3)), [3])
        self.assertEqual(
            apply_migrations(second, "beta", [recording(1, later, ["CREATE TABLE beta_1 (a)"])]),
            [1],
        )
        self.assertEqual(later, [3, 1])
        ledgers = second.execute(
            "SELECT sql FROM sqlite_master WHERE type = 'table' AND name LIKE '%migrations%'"
        ).fetchall()
        self.assertEqual([row[0] for row in ledgers], [definition])
        self.assertEqual(
            [(namespace, version) for namespace, version, _ in ledger_rows(second)],
            [("alpha", 1), ("alpha", 2), ("alpha", 3), ("beta", 1)],
        )

    def test_a_namespace_must_be_a_non_empty_string(self) -> None:
        for namespace in ("", None, 7):
            with self.subTest(namespace=namespace):
                with self.assertRaises(ValueError):
                    apply_migrations(self.conn, namespace, creating(self.log, 1))
                with self.assertRaises(ValueError):
                    schema_version(self.conn, namespace)
        self.assertEqual(self.log, [])
        self.assertEqual(table_names(self.conn), [])


class UserVersionTests(MigrationTestCase):
    def test_a_user_version_of_9_still_reads_9_after_the_migrations(self) -> None:
        self.conn.execute("PRAGMA user_version = 9")
        self.assertEqual(user_version(self.conn), 9)
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        self.assertEqual(user_version(self.conn), 9)
        self.conn.close()
        self.assertEqual(user_version(self.plain(self.path)), 9)

    def test_the_user_version_of_a_new_database_stays_0(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        self.assertEqual(user_version(self.conn), 0)

    def test_a_user_version_of_9_still_reads_9_after_a_failed_migration(self) -> None:
        self.conn.execute("PRAGMA user_version = 9")
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", [failing(1, RuntimeError("stop"))])
        self.assertEqual(user_version(self.conn), 9)


class FailureTests(MigrationTestCase):
    def test_a_migration_that_raises_leaves_the_namespace_at_its_earlier_version(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        migrations = creating(self.log, 1, 2) + [failing(3, RuntimeError("stop"))]
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", migrations)
        self.assertEqual(schema_version(self.conn, "alpha"), 2)
        self.assertFalse(self.conn.in_transaction)

    def test_none_of_a_failing_migrations_changes_are_in_the_file(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1))
        broken = failing(2, RuntimeError("stop"), ["CREATE TABLE half_made (a)"])
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", creating(self.log, 1) + [broken])
        self.assertEqual(table_names(self.conn), [MARKS_TABLE, LEDGER_TABLE, "step_1"])
        self.conn.close()
        self.assertEqual(table_names(self.plain(self.path)), [MARKS_TABLE, LEDGER_TABLE, "step_1"])

    def test_a_failing_migration_that_mixes_schema_and_data_rolls_back_whole(self) -> None:
        setup = recording(
            1,
            self.log,
            [
                "CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)",
                "INSERT INTO notes (id, body) VALUES (1, 'first'), (2, 'second')",
            ],
        )
        apply_migrations(self.conn, "alpha", [setup])
        broken = failing(
            2,
            RuntimeError("stop"),
            [
                "CREATE TABLE half_made (a)",
                "INSERT INTO half_made (a) VALUES (1)",
                "ALTER TABLE notes ADD COLUMN extra TEXT",
                "UPDATE notes SET body = 'changed', extra = 'x'",
                "CREATE INDEX notes_body ON notes (body)",
                "DELETE FROM notes WHERE id = 2",
                "DROP TABLE half_made",
                "CREATE TABLE made_last (a)",
            ],
        )
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", [setup, broken])
        self.conn.close()
        after = self.plain(self.path)
        self.assertEqual(table_names(after), [MARKS_TABLE, LEDGER_TABLE, "notes"])
        self.assertEqual(
            [row[1] for row in after.execute("PRAGMA table_info(notes)")], ["id", "body"]
        )
        self.assertEqual(
            after.execute("SELECT id, body FROM notes ORDER BY id").fetchall(),
            [(1, "first"), (2, "second")],
        )
        self.assertEqual(
            after.execute("SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'notes_body'").fetchall(),
            [],
        )
        self.assertEqual(schema_version(after, "alpha"), 1)

    def test_the_migrations_own_error_reaches_the_caller(self) -> None:
        error = KeyError("the migration's own error")
        with self.assertRaises(KeyError) as raised:
            apply_migrations(self.conn, "alpha", [failing(1, error)])
        self.assertIs(raised.exception, error)

    def test_a_failing_sql_statement_reaches_the_caller_as_sqlites_error(self) -> None:
        broken = recording(1, self.log, ["CREATE TABLE made (a)", "INSERT INTO no_such_table VALUES (1)"])
        with self.assertRaises(sqlite3.OperationalError):
            apply_migrations(self.conn, "alpha", [broken])
        self.assertEqual(table_names(self.conn), [])
        self.assertEqual(schema_version(self.conn, "alpha"), 0)

    def test_earlier_migrations_of_the_same_call_stay_applied_and_recorded(self) -> None:
        migrations = creating(self.log, 1, 2) + [
            failing(3, RuntimeError("stop"), ["CREATE TABLE half_made (a)"])
        ]
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", migrations)
        self.conn.close()
        after = self.plain(self.path)
        self.assertEqual(table_names(after), [MARKS_TABLE, LEDGER_TABLE, "step_1", "step_2"])
        self.assertEqual(schema_version(after, "alpha"), 2)

    def test_a_failure_in_migration_2_of_3_leaves_3_unrun(self) -> None:
        migrations = [
            recording(1, self.log, ["CREATE TABLE step_1 (a)"]),
            failing(2, RuntimeError("stop")),
            recording(3, self.log, ["CREATE TABLE step_3 (a)"]),
        ]
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", migrations)
        self.assertEqual(self.log, [1])
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.assertNotIn("step_3", table_names(self.conn))

    def test_a_first_migration_that_fails_leaves_no_ledger_table(self) -> None:
        with self.assertRaises(RuntimeError):
            apply_migrations(
                self.conn, "alpha", [failing(1, RuntimeError("stop"), ["CREATE TABLE half_made (a)"])]
            )
        self.assertEqual(table_names(self.conn), [])
        self.assertEqual(schema_version(self.conn, "alpha"), 0)

    def test_a_first_migration_that_commits_then_fails_leaves_an_empty_ledger_table(self) -> None:
        def commits_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (v)")
            conn.commit()
            raise RuntimeError("after commit")

        with self.assertRaises(MigrationTransactionError):
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_raises)])
        # The commit kept the ledger table made in its transaction, with no row.
        self.assertEqual(table_names(self.conn), [MARKS_TABLE, LEDGER_TABLE, "made"])
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(mark_count(self.conn), 0)

    def test_a_migration_that_failed_is_applied_by_the_next_call_once_it_works(self) -> None:
        with self.assertRaises(RuntimeError):
            apply_migrations(
                self.conn,
                "alpha",
                creating(self.log, 1) + [failing(2, RuntimeError("stop"), ["CREATE TABLE step_2 (a)"])],
            )
        retried: List[int] = []
        applied = apply_migrations(self.conn, "alpha", creating(retried, 1, 2))
        self.assertEqual(retried, [2])
        self.assertEqual(applied, [2])
        self.assertEqual(schema_version(self.conn, "alpha"), 2)

    def test_a_failure_in_one_namespace_leaves_another_namespaces_version(self) -> None:
        beta = [recording(n, self.log, [f"CREATE TABLE beta_{n} (a)"]) for n in (1, 2)]
        apply_migrations(self.conn, "beta", beta)
        with self.assertRaises(RuntimeError):
            apply_migrations(self.conn, "alpha", [failing(1, RuntimeError("stop"))])
        self.assertEqual(schema_version(self.conn, "beta"), 2)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)


class RefusedListTests(MigrationTestCase):
    def assert_refused_before_anything_runs(self, numbers: List[int]) -> None:
        before = self.path.read_bytes()
        with self.assertRaises(MigrationListError):
            apply_migrations(self.conn, "alpha", creating(self.log, *numbers))
        self.assertEqual(self.log, [])
        self.assertEqual(table_names(self.conn), [])
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(self.path.read_bytes(), before)

    def test_a_list_with_a_gap_is_refused_before_any_migration_runs(self) -> None:
        self.assert_refused_before_anything_runs([1, 3])

    def test_a_list_with_a_repeated_number_is_refused_before_any_migration_runs(self) -> None:
        self.assert_refused_before_anything_runs([1, 2, 2])

    def test_a_list_that_does_not_start_at_1_is_refused(self) -> None:
        self.assert_refused_before_anything_runs([2, 3])
        self.assert_refused_before_anything_runs([0, 1])

    def test_a_refused_list_leaves_the_file_with_no_ledger_table(self) -> None:
        with self.assertRaises(MigrationListError):
            apply_migrations(self.conn, "alpha", creating(self.log, 1, 3))
        self.conn.close()
        self.assertEqual(table_names(self.plain(self.path)), [])

    def test_a_refused_list_is_a_value_error_that_names_the_numbers(self) -> None:
        with self.assertRaises(ValueError) as raised:
            apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 4))
        self.assertIn("[1, 2, 4]", str(raised.exception))

    def test_a_gap_is_refused_on_a_namespace_that_already_has_a_version(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        rows = ledger_rows(self.conn)
        later: List[int] = []
        with self.assertRaises(MigrationListError):
            apply_migrations(self.conn, "alpha", creating(later, 1, 2, 4))
        self.assertEqual(later, [])
        self.assertEqual(ledger_rows(self.conn), rows)

    def test_a_number_that_is_not_an_integer_is_refused(self) -> None:
        for number in (True, 1.0, "1", None):
            with self.subTest(number=number):
                with self.assertRaises(MigrationListError):
                    apply_migrations(self.conn, "alpha", [recording(number, self.log)])
        self.assertEqual(self.log, [])


class TooNewTests(MigrationTestCase):
    def setUp(self) -> None:
        super().setUp()
        apply_migrations(self.conn, "alpha", creating(self.log, *range(1, 8)))
        self.log.clear()

    def test_a_recorded_version_above_the_highest_migration_given_is_refused(self) -> None:
        with self.assertRaises(SchemaTooNewError):
            apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3, 4))
        self.assertEqual(self.log, [])

    def test_the_error_names_the_recorded_version_and_the_highest_given(self) -> None:
        with self.assertRaises(SchemaTooNewError) as raised:
            apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3, 4))
        message = str(raised.exception)
        self.assertIn("schema version 7", message)
        self.assertIn("highest migration given is 4", message)
        self.assertEqual(raised.exception.recorded, 7)
        self.assertEqual(raised.exception.highest, 4)
        self.assertEqual(raised.exception.namespace, "alpha")

    def test_nothing_in_the_file_changes_after_the_refusal(self) -> None:
        before_bytes = self.path.read_bytes()
        before_rows = ledger_rows(self.conn)
        before_tables = table_names(self.conn)
        with self.assertRaises(SchemaTooNewError):
            apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3, 4))
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(ledger_rows(self.conn), before_rows)
        self.assertEqual(table_names(self.conn), before_tables)
        self.assertEqual(schema_version(self.conn, "alpha"), 7)
        self.assertEqual(self.path.read_bytes(), before_bytes)

    def test_an_empty_list_is_refused_for_a_namespace_with_a_recorded_version(self) -> None:
        with self.assertRaises(SchemaTooNewError) as raised:
            apply_migrations(self.conn, "alpha", [])
        self.assertEqual((raised.exception.recorded, raised.exception.highest), (7, 0))

    def test_another_namespace_in_the_same_file_is_not_refused(self) -> None:
        applied = apply_migrations(
            self.conn, "beta", [recording(1, self.log, ["CREATE TABLE beta_1 (a)"])]
        )
        self.assertEqual(applied, [1])
        self.assertEqual(schema_version(self.conn, "alpha"), 7)


class CommitTests(MigrationTestCase):
    def test_applied_migrations_are_in_the_file_after_a_close_without_a_commit(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2, 3))
        self.assertFalse(self.conn.in_transaction)
        self.conn.close()
        reopened = self.open(self.path)
        self.assertEqual(table_names(reopened), [MARKS_TABLE, LEDGER_TABLE, "step_1", "step_2", "step_3"])
        self.assertEqual(schema_version(reopened, "alpha"), 3)

    def test_each_migration_is_committed_before_the_next_one_runs(self) -> None:
        seen_by_another_connection: List[tuple] = []

        def look_from_outside(conn: sqlite3.Connection) -> None:
            outside = sqlite3.connect(str(self.path), timeout=1.0)
            try:
                seen_by_another_connection.append(
                    (schema_version(outside, "alpha"), table_names(outside))
                )
            finally:
                outside.close()
            conn.execute("CREATE TABLE step_2 (a)")

        migrations = creating(self.log, 1) + [Migration(2, look_from_outside)]
        apply_migrations(self.conn, "alpha", migrations)
        self.assertEqual(seen_by_another_connection, [(1, [MARKS_TABLE, LEDGER_TABLE, "step_1"])])
        self.assertEqual(schema_version(self.conn, "alpha"), 2)

    def test_a_connection_with_a_transaction_open_is_refused(self) -> None:
        self.conn.execute("CREATE TABLE theirs (a)")
        self.conn.execute("INSERT INTO theirs (a) VALUES (1)")
        self.assertTrue(self.conn.in_transaction)
        with self.assertRaises(MigrationTransactionError):
            apply_migrations(self.conn, "alpha", creating(self.log, 1))
        self.assertEqual(self.log, [])
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        self.assertEqual(self.conn.execute("SELECT count(*) FROM theirs").fetchone()[0], 0)

    def test_a_refused_call_leaves_the_callers_transaction_and_its_pending_row(self) -> None:
        self.conn.execute("CREATE TABLE theirs (a)")
        self.conn.commit()
        self.conn.execute("INSERT INTO theirs (a) VALUES (1)")
        self.assertTrue(self.conn.in_transaction)
        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", creating(self.log, 1))
        self.assertIn("no transaction open", str(caught.exception))
        self.assertNotIn(MAY_STILL_BE_OPEN, str(caught.exception))
        self.assertTrue(self.conn.in_transaction)
        self.assertEqual(self.conn.execute("SELECT a FROM theirs").fetchall()[0][0], 1)
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))
        self.assertEqual(self.log, [])

    def test_an_autocommit_migration_that_commits_and_reopens_the_savepoint_is_undefined(
        self,
    ) -> None:
        """Documents a case the helper does not define: on a connection in
        autocommit mode, a migration that commits and opens the helper's
        savepoint again is recorded as applied, and the call then fails with
        SQLite's own error from the helper's ``COMMIT``."""
        autocommit = sqlite3.connect(str(self.tmp / "autocommit.db"), isolation_level=None)
        self.addCleanup(autocommit.close)

        def commits_reopens_then_returns(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.execute("COMMIT")
            conn.execute("SAVEPOINT apt_local_migration")

        with self.assertRaises(sqlite3.OperationalError) as caught:
            apply_migrations(autocommit, "alpha", [Migration(1, commits_reopens_then_returns)])
        self.assertIn("no transaction is active", str(caught.exception))
        self.assertEqual([row[:2] for row in ledger_rows(autocommit)], [("alpha", 1)])
        self.assertEqual(schema_version(autocommit, "alpha"), 1)
        self.assertIn("made", table_names(autocommit))
        self.assertFalse(autocommit.in_transaction)

    def test_a_migration_that_commits_is_refused_and_not_recorded(self) -> None:
        def commits(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.commit()
            conn.execute("INSERT INTO made (a) VALUES (1)")

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits)])
        self.assertIn("may still be in the database", str(caught.exception))
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_migration_that_calls_executescript_is_refused_and_not_recorded(self) -> None:
        def scripted(conn: sqlite3.Connection) -> None:
            conn.executescript("CREATE TABLE made (a); INSERT INTO made (a) VALUES (1);")

        with self.assertRaises(MigrationTransactionError):
            apply_migrations(self.conn, "alpha", [Migration(1, scripted)])
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_migration_that_rolls_back_is_refused_and_not_recorded(self) -> None:
        def rolls_back(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.rollback()

        with self.assertRaises(MigrationTransactionError):
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back)])
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(table_names(self.conn), [])

    def test_a_migration_that_commits_then_raises_is_refused_from_its_error(self) -> None:
        cause = RuntimeError("after commit")

        def commits_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.commit()
            raise cause

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_raises)])
        self.assertIs(caught.exception.__cause__, cause)
        self.assertIn("may still be in the database", str(caught.exception))
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(ledger_row_count(self.conn), 0)
        # What the migration committed is not undone: the error says it may remain.
        self.assertIn("made", table_names(self.conn))
        self.assertFalse(self.conn.in_transaction)

    def test_a_migration_that_commits_leaves_nothing_another_connection_counts(self) -> None:
        seen: List[tuple] = []

        def commits_then_looks(conn: sqlite3.Connection) -> None:
            conn.commit()
            outside = sqlite3.connect(str(self.path))
            try:
                seen.append(
                    (schema_version(outside, "alpha"), migration_history(outside, "alpha"))
                )
            finally:
                outside.close()
            raise RuntimeError("after looking")

        with self.assertRaises(MigrationTransactionError):
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_looks)])
        self.assertEqual(seen, [(0, [])])

    def test_a_migration_that_commits_then_is_interrupted_is_interrupted(self) -> None:
        interrupt = KeyboardInterrupt()

        def commits_then_interrupted(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.commit()
            raise interrupt

        with self.assertRaises(KeyboardInterrupt) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_interrupted)])
        self.assertIs(caught.exception, interrupt)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_cleanup_that_fails_keeps_the_migrations_error_as_the_cause(self) -> None:
        conn = sqlite3.connect(str(self.path), timeout=0.05)
        self.addCleanup(conn.close)
        blocker = sqlite3.connect(str(self.path), timeout=0.05, isolation_level=None)
        self.addCleanup(blocker.close)
        cause = RuntimeError("after commit, with the file locked")

        def commits_then_raises_while_locked(c: sqlite3.Connection) -> None:
            c.commit()
            blocker.execute("BEGIN IMMEDIATE")
            raise cause

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(conn, "alpha", [Migration(1, commits_then_raises_while_locked)])
        self.assertIs(caught.exception.__cause__, cause)
        self.assertIsInstance(caught.exception.__context__, sqlite3.OperationalError)
        blocker.execute("ROLLBACK")
        self.assertFalse(conn.in_transaction)
        # The mark the cleanup could not delete is left, never counted, and
        # stops no later attempt.
        self.assertEqual(schema_version(conn, "alpha"), 0)
        self.assertEqual(migration_history(conn, "alpha"), [])
        self.assertEqual(ledger_row_count(conn), 0)
        self.assertEqual(mark_count(conn), 1)
        self.assertEqual(apply_migrations(conn, "alpha", creating(self.log, 1)), [1])
        self.assertEqual([n for n, _ in migration_history(conn, "alpha")], [1])
        self.assertEqual(ledger_row_count(conn), 1)
        self.assertEqual(mark_count(conn), 1)

    def test_a_migration_that_commits_writes_then_raises_is_refused(self) -> None:
        cause = RuntimeError("after commit and a write")

        def commits_writes_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.commit()
            conn.execute("INSERT INTO made (a) VALUES (1)")
            raise cause

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_writes_then_raises)])
        self.assertIs(caught.exception.__cause__, cause)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_migration_that_rolls_back_then_raises_keeps_its_own_error(self) -> None:
        cause = RuntimeError("after rollback")

        def rolls_back_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.rollback()
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back_then_raises)])
        self.assertIs(caught.exception, cause)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(table_names(self.conn), [])
        self.assertFalse(self.conn.in_transaction)

    def test_a_rollback_then_a_committed_insert_then_a_raise_keeps_its_own_error(self) -> None:
        self.conn.execute("CREATE TABLE t (x)")
        self.conn.commit()
        cause = RuntimeError("after a rollback, an insert and a commit")

        def rolls_back_inserts_commits_raises(conn: sqlite3.Connection) -> None:
            conn.rollback()
            conn.execute("INSERT INTO t VALUES (1)")
            conn.commit()
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back_inserts_commits_raises)])
        self.assertIs(caught.exception, cause)
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        # The ledger table was made in the rolled-back transaction: none is left.
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))
        self.assertEqual(mark_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)
        # What it committed outside the helper's transaction is not undone.
        self.assertEqual([tuple(row) for row in self.conn.execute("SELECT x FROM t")], [(1,)])

    def test_a_rollback_then_a_create_then_a_raise_keeps_its_own_error(self) -> None:
        cause = ValueError("after a rollback and a create")

        def rolls_back_creates_raises(conn: sqlite3.Connection) -> None:
            conn.rollback()
            conn.execute("CREATE TABLE kept (x)")
            raise cause

        with self.assertRaises(ValueError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back_creates_raises)])
        self.assertIs(caught.exception, cause)
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        # The ledger table was made in the rolled-back transaction: none is left.
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))
        self.assertEqual(mark_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)
        # The CREATE committed at once, outside the helper's transaction.
        self.assertIn("kept", table_names(self.conn))

    def test_a_first_migration_that_rolls_back_creates_commits_and_raises_leaves_only_its_table(
        self,
    ) -> None:
        cause = ValueError("after a rollback, a create and a commit")

        def rolls_back_creates_commits_raises(conn: sqlite3.Connection) -> None:
            conn.rollback()
            conn.execute("CREATE TABLE kept (x)")
            conn.commit()
            raise cause

        with self.assertRaises(ValueError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back_creates_commits_raises)])
        self.assertIs(caught.exception, cause)
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        # It committed, but not the helper's transaction: neither the ledger
        # table nor the marks table is left, only the migration's own table.
        self.assertEqual(table_names(self.conn), ["kept"])
        self.assertFalse(self.conn.in_transaction)

    def test_a_rollback_then_a_create_then_a_return_makes_no_commit_claim(self) -> None:
        def rolls_back_creates_returns(conn: sqlite3.Connection) -> None:
            conn.rollback()
            conn.execute("CREATE TABLE kept (x)")

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back_creates_returns)])
        text = str(caught.exception)
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn("what was still open is rolled back", text)
        self.assertIn(
            "anything it committed (a commit, a schema statement outside a transaction, or executescript) is not undone",
            text,
        )
        # No claim either way about a commit: "recorded nothing" is about
        # this attempt's ledger row, never about what the migration committed.
        self.assertNotIn("committed nothing", text)
        self.assertNotIn("nothing was committed", text)
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        # The ledger table was made in the rolled-back transaction: none is left.
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))
        self.assertEqual(mark_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)
        self.assertIn("kept", table_names(self.conn))

    def test_a_rollback_then_an_uncommitted_insert_then_a_return_loses_the_insert(self) -> None:
        self.conn.execute("CREATE TABLE t (x)")
        self.conn.commit()

        def rolls_back_inserts_returns(conn: sqlite3.Connection) -> None:
            conn.rollback()
            conn.execute("INSERT INTO t VALUES (1)")

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, rolls_back_inserts_returns)])
        text = str(caught.exception)
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn("what was still open is rolled back", text)
        self.assertIn(
            "anything it committed (a commit, a schema statement outside a transaction, or executescript) is not undone",
            text,
        )
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(mark_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)
        # The helper rolled back the INSERT the migration left open.
        outside = sqlite3.connect(str(self.path))
        try:
            self.assertEqual(outside.execute("SELECT count(*) FROM t").fetchone()[0], 0)
        finally:
            outside.close()

    def test_an_on_conflict_rollback_reaches_the_caller_as_itself(self) -> None:
        migration = Migration(
            1,
            lambda conn: [
                conn.execute(statement)
                for statement in (
                    "CREATE TABLE t (a UNIQUE ON CONFLICT ROLLBACK)",
                    "INSERT INTO t VALUES (1)",
                    "INSERT INTO t VALUES (1)",
                )
            ],
        )
        with self.assertRaises(sqlite3.IntegrityError) as caught:
            apply_migrations(self.conn, "alpha", [migration])
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(table_names(self.conn), [])
        self.assertFalse(self.conn.in_transaction)

    def test_a_triggers_raise_rollback_reaches_the_caller_as_itself(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1))

        def trips_the_trigger(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE guarded (a)")
            conn.execute(
                "CREATE TRIGGER no_rows BEFORE INSERT ON guarded "
                "BEGIN SELECT RAISE(ROLLBACK, 'no'); END"
            )
            conn.execute("INSERT INTO guarded VALUES (1)")

        with self.assertRaises(sqlite3.IntegrityError) as caught:
            apply_migrations(
                self.conn, "alpha", creating(self.log, 1) + [Migration(2, trips_the_trigger)]
            )
        self.assertIn("no", str(caught.exception))
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.assertEqual([n for n, _ in migration_history(self.conn, "alpha")], [1])
        self.assertEqual(ledger_row_count(self.conn), 1)
        self.assertNotIn("guarded", table_names(self.conn))
        self.assertFalse(self.conn.in_transaction)

    def test_a_migration_that_raises_inside_its_transaction_keeps_its_own_error(self) -> None:
        cause = RuntimeError("inside")
        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(
                self.conn, "alpha", [failing(1, cause, ["CREATE TABLE half_made (a)"])]
            )
        self.assertIs(caught.exception, cause)
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertNotIn("half_made", table_names(self.conn))
        self.assertFalse(self.conn.in_transaction)

    def test_a_successful_migration_leaves_the_marks_table_empty(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1, 2))
        self.assertIn(MARKS_TABLE, table_names(self.conn))
        self.assertEqual(mark_count(self.conn), 0)

    def test_an_unfinished_select_on_the_connection_does_not_fail_a_migration(self) -> None:
        self.conn.execute("CREATE TABLE src (v)")
        self.conn.executemany("INSERT INTO src VALUES (?)", [(1,), (2,), (3,)])
        self.conn.commit()
        for number in (1, 2):
            with self.subTest(number=number):
                pending = self.conn.execute("SELECT v FROM src")
                pending.fetchone()
                migrations = [
                    Migration(n, lambda conn, n=n: conn.execute(f"CREATE TABLE a_{n} (x)"))
                    for n in range(1, number + 1)
                ]
                self.assertEqual(apply_migrations(self.conn, "ns", migrations), [number])
                self.assertEqual(schema_version(self.conn, "ns"), number)
                self.assertIn(f"a_{number}", table_names(self.conn))
                self.assertEqual(mark_count(self.conn), 0)
                pending.close()
        self.assertEqual(
            [type(applied_at) for _, _, applied_at in ledger_rows(self.conn)], [str, str]
        )

    def test_a_stale_mark_never_affects_another_attempt(self) -> None:
        self.conn.execute(f"CREATE TABLE {MARKS_TABLE} (mark TEXT PRIMARY KEY)")
        self.conn.execute(f"INSERT INTO {MARKS_TABLE} (mark) VALUES ('left by a failed cleanup')")
        self.conn.commit()
        self.assertEqual(apply_migrations(self.conn, "alpha", creating(self.log, 1, 2)), [1, 2])
        self.assertEqual(schema_version(self.conn, "alpha"), 2)
        with self.assertRaises(RuntimeError):
            apply_migrations(
                self.conn, "alpha", creating(self.log, 1, 2) + [failing(3, RuntimeError("stop"))]
            )

        def commits_then_raises(conn: sqlite3.Connection) -> None:
            conn.commit()
            raise RuntimeError("after commit")

        with self.assertRaises(MigrationTransactionError):
            apply_migrations(
                self.conn, "alpha", creating(self.log, 1, 2) + [Migration(3, commits_then_raises)]
            )
        self.assertEqual(schema_version(self.conn, "alpha"), 2)
        rows = self.conn.execute(f"SELECT mark FROM {MARKS_TABLE}").fetchall()
        self.assertEqual([row[0] for row in rows], ["left by a failed cleanup"])

    def race(self, ends_a: Callable[[], None]) -> Dict[str, object]:
        """Connection A's migration 1 commits; connection B applies migration 1
        of the same namespace to completion; then A's migration ends with
        ``ends_a``. Each connection is opened, used and closed in its own thread."""
        a_committed = threading.Event()
        b_done = threading.Event()
        outcome: Dict[str, object] = {}

        def a_migration(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE a_made (a)")
            conn.commit()
            a_committed.set()
            if not b_done.wait(30):
                raise AssertionError("B never finished")
            ends_a()

        def run_a() -> None:
            conn = open_database(self.path)
            try:
                outcome["a"] = apply_migrations(conn, "ns", [Migration(1, a_migration)])
            except BaseException as err:  # the outcome under test
                outcome["a"] = err
            finally:
                a_committed.set()
                conn.close()

        def run_b() -> None:
            a_committed.wait(30)
            conn = open_database(self.path)
            try:
                migration = recording(1, [], ["CREATE TABLE b_made (a)"])
                outcome["b"] = apply_migrations(conn, "ns", [migration])
            except BaseException as err:
                outcome["b"] = err
            finally:
                b_done.set()
                conn.close()

        threads = [threading.Thread(target=run_a), threading.Thread(target=run_b)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join(60)
        self.assertFalse(any(thread.is_alive() for thread in threads))
        return outcome

    def test_a_commit_then_raise_raced_by_another_connection_is_still_refused(self) -> None:
        cause = RuntimeError("A failed after its commit")

        def raises() -> None:
            raise cause

        outcome = self.race(raises)
        self.assertIsInstance(outcome["a"], MigrationTransactionError)
        self.assertIs(outcome["a"].__cause__, cause)
        self.assertIn("may still be in the database", str(outcome["a"]))
        self.assertEqual(outcome["b"], [1])
        rows = ledger_rows(self.conn)
        self.assertEqual([(ns, v) for ns, v, _ in rows], [("ns", 1)])
        self.assertIsInstance(rows[0][2], str)
        self.assertEqual(mark_count(self.conn), 0)
        self.assertEqual(table_names(self.conn), ["a_made", MARKS_TABLE, LEDGER_TABLE, "b_made"])

    def test_a_commit_then_return_raced_by_another_connection_is_still_refused(self) -> None:
        outcome = self.race(lambda: None)
        self.assertIsInstance(outcome["a"], MigrationTransactionError)
        self.assertIn("may still be in the database", str(outcome["a"]))
        self.assertEqual(outcome["b"], [1])
        rows = ledger_rows(self.conn)
        self.assertEqual([(ns, v) for ns, v, _ in rows], [("ns", 1)])
        self.assertIsInstance(rows[0][2], str)
        self.assertEqual(mark_count(self.conn), 0)

    def test_a_raced_commit_then_raise_says_only_that_this_attempt_recorded_nothing(
        self,
    ) -> None:
        def raises() -> None:
            raise RuntimeError("A failed after its commit")

        outcome = self.race(raises)
        text = str(outcome["a"])
        self.assertIn("this attempt recorded nothing for it", text)
        self.assertNotIn("not recorded as applied", text)
        self.assertEqual(outcome["b"], [1])
        self.assertEqual([number for number, _ in migration_history(self.conn, "ns")], [1])
        self.assertEqual(schema_version(self.conn, "ns"), 1)

    def test_a_raced_commit_then_return_says_only_that_this_attempt_recorded_nothing(
        self,
    ) -> None:
        outcome = self.race(lambda: None)
        text = str(outcome["a"])
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn("this attempt recorded nothing for it", text)
        self.assertNotIn("not recorded as applied", text)
        self.assertEqual(outcome["b"], [1])
        self.assertEqual([number for number, _ in migration_history(self.conn, "ns")], [1])
        self.assertEqual(schema_version(self.conn, "ns"), 1)

    def last_mark_deleted_after_as_rollback(
        self, a_migration: Callable[[sqlite3.Connection], None]
    ) -> Dict[str, object]:
        """Connection C's migration 1 commits and waits; connection A then
        applies migration 1 of the same namespace, ``a_migration``, which
        fails. Right after A's cleanup rolls back, and before A looks for its
        mark, C's migration raises and C's cleanup deletes the last mark,
        C's own, leaving the marks table empty. Each connection is opened, used and closed in
        its own thread."""
        c_committed = threading.Event()
        a_rolled_back = threading.Event()
        c_done = threading.Event()
        outcome: Dict[str, object] = {}
        a_thread: Dict[str, threading.Thread] = {}
        real_roll_back = migrations_module._roll_back

        def roll_back(conn: sqlite3.Connection) -> None:
            real_roll_back(conn)
            if threading.current_thread() is a_thread["a"] and not a_rolled_back.is_set():
                a_rolled_back.set()
                if not c_done.wait(30):
                    raise AssertionError("C never finished")

        def c_migration(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE c_made (a)")
            conn.commit()
            c_committed.set()
            if not a_rolled_back.wait(30):
                raise AssertionError("A never rolled back")
            raise RuntimeError("C failed after its commit")

        def run_c() -> None:
            conn = open_database(self.path)
            try:
                outcome["c"] = apply_migrations(conn, "ns", [Migration(1, c_migration)])
            except BaseException as err:  # the outcome under test
                outcome["c"] = err
            finally:
                c_committed.set()
                c_done.set()
                conn.close()

        def run_a() -> None:
            c_committed.wait(30)
            conn = open_database(self.path)
            try:
                outcome["a"] = apply_migrations(conn, "ns", [Migration(1, a_migration)])
            except BaseException as err:
                outcome["a"] = err
            finally:
                a_rolled_back.set()
                conn.close()

        a_thread["a"] = threading.Thread(target=run_a)
        threads = [threading.Thread(target=run_c), a_thread["a"]]
        with mock.patch.object(migrations_module, "_roll_back", roll_back):
            for thread in threads:
                thread.start()
            for thread in threads:
                thread.join(60)
        self.assertFalse(any(thread.is_alive() for thread in threads))
        return outcome

    def test_a_raise_keeps_its_own_error_when_another_connection_deletes_the_last_mark(
        self,
    ) -> None:
        cause = ValueError("A plain failure")

        def raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE a_made (a)")
            raise cause

        outcome = self.last_mark_deleted_after_as_rollback(raises)
        self.assertIs(outcome["a"], cause)
        self.assertIsInstance(outcome["c"], MigrationTransactionError)
        self.assertIn("may still be in the database", str(outcome["c"]))
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertEqual(mark_count(self.conn), 0)
        self.assertEqual(table_names(self.conn), [MARKS_TABLE, LEDGER_TABLE, "c_made"])

    def test_a_rollback_then_return_is_refused_without_a_commit_claim_when_the_last_mark_goes(
        self,
    ) -> None:
        def rolls_back(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE a_made (a)")
            conn.rollback()

        outcome = self.last_mark_deleted_after_as_rollback(rolls_back)
        self.assertIsInstance(outcome["a"], MigrationTransactionError)
        self.assertIn("release of its savepoint then failed", str(outcome["a"]))
        self.assertNotIn("may still be in the database", str(outcome["a"]))
        self.assertIn("what was still open is rolled back", str(outcome["a"]))
        self.assertIn("anything it committed", str(outcome["a"]))
        self.assertNotIn("cleaning up after it failed", str(outcome["a"]))
        self.assertIsInstance(outcome["c"], MigrationTransactionError)
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertEqual(mark_count(self.conn), 0)
        self.assertEqual(table_names(self.conn), [MARKS_TABLE, LEDGER_TABLE, "c_made"])

    def locked_after_the_helpers_rollback(
        self, migration: Callable[[sqlite3.Connection], None]
    ) -> Dict[str, object]:
        """Apply ``migration`` as migration 1 on a connection that waits 0.05s
        for a lock, while another connection takes ``BEGIN EXCLUSIVE`` right
        after the helper's first rollback, so the mark lookup that follows is
        refused with ``database is locked``. The lock is released before this
        returns."""
        conn = sqlite3.connect(str(self.path), timeout=0.05)
        self.addCleanup(conn.close)
        blocker = sqlite3.connect(str(self.path), timeout=0.05, isolation_level=None)
        self.addCleanup(blocker.close)
        real_roll_back = migrations_module._roll_back
        locked: List[bool] = []

        def roll_back(c: sqlite3.Connection) -> None:
            real_roll_back(c)
            if not locked:
                locked.append(True)
                blocker.execute("BEGIN EXCLUSIVE")

        outcome: Dict[str, object] = {"conn": conn}
        with mock.patch.object(migrations_module, "_roll_back", roll_back):
            try:
                outcome["result"] = apply_migrations(conn, "alpha", [Migration(1, migration)])
            except BaseException as err:  # the outcome under test
                outcome["error"] = err
        self.assertEqual(locked, [True])
        blocker.execute("ROLLBACK")
        return outcome

    def test_a_raise_keeps_its_own_error_when_the_mark_lookup_is_locked_out(self) -> None:
        cause = ValueError("an ordinary failure")

        def creates_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            raise cause

        outcome = self.locked_after_the_helpers_rollback(creates_then_raises)
        conn = outcome["conn"]
        self.assertIs(outcome["error"], cause)
        self.assertIsNone(cause.__cause__)
        self.assertIsNone(cause.__context__)
        self.assertEqual(schema_version(conn, "alpha"), 0)
        self.assertEqual(migration_history(conn, "alpha"), [])
        self.assertNotIn("made", table_names(conn))
        self.assertFalse(conn.in_transaction)

    def test_a_return_with_a_failed_release_and_the_lookup_locked_out_claims_no_commit(
        self,
    ) -> None:
        def rolls_back_then_returns(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.rollback()

        outcome = self.locked_after_the_helpers_rollback(rolls_back_then_returns)
        conn = outcome["conn"]
        error = outcome["error"]
        self.assertIsInstance(error, MigrationTransactionError)
        self.assertIsInstance(error.__cause__, sqlite3.OperationalError)
        self.assertIn("locked", str(error.__cause__))
        text = str(error)
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn("whether it committed is not known", text)
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(conn, "alpha"), 0)
        self.assertEqual(migration_history(conn, "alpha"), [])
        self.assertNotIn("made", table_names(conn))
        self.assertFalse(conn.in_transaction)

    def test_a_migration_that_releases_the_savepoint_is_refused_for_what_was_seen(self) -> None:
        def releases_then_returns(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE z (a)")
            conn.execute("RELEASE apt_local_migration")

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, releases_then_returns)])
        text = str(caught.exception)
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn(
            "for example because the savepoint was gone, removed by a commit, a rollback, "
            "executescript, or releasing it",
            text,
        )
        self.assertNotIn("ended the transaction", text)
        self.assertIn("what was still open is rolled back", text)
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertNotIn("z", table_names(self.conn))
        self.assertEqual(mark_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_commit_then_a_reopened_savepoint_then_a_raise_leaves_no_mark(self) -> None:
        cause = RuntimeError("after reopening the savepoint")

        def commits_reopens_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")
            conn.commit()
            conn.execute("SAVEPOINT apt_local_migration")
            raise cause

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_reopens_then_raises)])
        self.assertIs(caught.exception.__cause__, cause)
        self.assertIn("may still be in the database", str(caught.exception))
        self.assertEqual(mark_count(self.conn), 0)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_commit_then_a_reopened_savepoint_then_a_failing_clock_leaves_its_mark(
        self,
    ) -> None:
        def commits_reopens_then_returns(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")
            conn.commit()
            conn.execute("SAVEPOINT apt_local_migration")

        with self.assertRaises(TypeError) as caught:
            apply_migrations(
                self.conn,
                "alpha",
                [Migration(1, commits_reopens_then_returns)],
                clock=lambda: 5,  # type: ignore[arg-type, return-value]
            )
        self.assertIn("the clock must return a non-empty string", str(caught.exception))
        self.assertEqual(mark_count(self.conn), 1)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_first_migration_that_rolls_back_and_reopens_the_savepoint_records_nothing(
        self,
    ) -> None:
        def creates_rolls_back_reopens_then_returns(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")
            conn.rollback()
            conn.execute("SAVEPOINT apt_local_migration")

        with self.assertRaises(sqlite3.OperationalError):
            apply_migrations(
                self.conn, "alpha", [Migration(1, creates_rolls_back_reopens_then_returns)]
            )
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(table_names(self.conn), [])
        self.assertFalse(self.conn.in_transaction)

    def test_a_file_migrated_before_the_marks_table_gets_none_with_nothing_to_apply(
        self,
    ) -> None:
        self.conn.execute(
            f"CREATE TABLE {LEDGER_TABLE} ("
            " namespace TEXT NOT NULL, version INTEGER NOT NULL, applied_at TEXT NOT NULL,"
            " PRIMARY KEY (namespace, version))"
        )
        self.conn.execute(
            f"INSERT INTO {LEDGER_TABLE} (namespace, version, applied_at)"
            " VALUES ('alpha', 1, '2026-01-01T00:00:00+00:00')"
        )
        self.conn.commit()
        self.assertEqual(apply_migrations(self.conn, "alpha", creating(self.log, 1)), [])
        self.assertEqual(self.log, [])
        self.assertNotIn(MARKS_TABLE, table_names(self.conn))

    def test_a_release_interrupted_with_the_savepoint_there_is_reported_as_failed(
        self,
    ) -> None:
        armed = [False]

        def cancels_once() -> int:
            if armed[0]:
                armed[0] = False
                return 1
            return 0

        def creates_then_arms(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")
            armed[0] = True

        self.conn.set_progress_handler(cancels_once, 1)
        try:
            with self.assertRaises(MigrationTransactionError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates_then_arms)])
        finally:
            self.conn.set_progress_handler(None, 1)
        cause = caught.exception.__cause__
        self.assertIsInstance(cause, sqlite3.OperationalError)
        self.assertEqual(str(cause), "interrupted")
        self.assertIn("release of its savepoint then failed", str(caught.exception))
        self.assertNotIn("t", table_names(self.conn))
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def assert_nothing_open_and_nothing_recorded(self, conn: sqlite3.Connection) -> None:
        """No transaction on ``conn``, nothing recorded, and another connection
        can take the file's write lock."""
        self.assertFalse(conn.in_transaction)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertNotIn("t", table_names(self.conn))
        self.assertEqual(mark_count(self.conn), 0)
        other = sqlite3.connect(str(self.path), timeout=0.05, isolation_level=None)
        self.addCleanup(other.close)
        other.execute("BEGIN IMMEDIATE")
        other.execute("ROLLBACK")

    def test_a_release_an_authorizer_denies_is_reported_as_failed_with_nothing_open(
        self,
    ) -> None:
        def denies_release(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_SAVEPOINT and arg1 == "RELEASE":
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")

        self.conn.set_authorizer(denies_release)
        try:
            with self.assertRaises(MigrationTransactionError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertIsInstance(caught.exception.__cause__, sqlite3.DatabaseError)
        self.assertNotIsInstance(caught.exception.__cause__, sqlite3.OperationalError)
        self.assertIn("release of its savepoint then failed", str(caught.exception))
        self.assertNotIn("may still be in the database", str(caught.exception))
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_release_that_raises_memory_error_is_reported_as_failed_with_nothing_open(
        self,
    ) -> None:
        raised = MemoryError("no memory for the release")

        class ReleaseRunsOutOfMemory(sqlite3.Connection):
            def execute(self, sql, *args):  # type: ignore[override]
                if sql == "RELEASE apt_local_migration":
                    raise raised
                return super().execute(sql, *args)

        conn = sqlite3.connect(str(self.path), factory=ReleaseRunsOutOfMemory)
        self.addCleanup(conn.close)

        def creates(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE t (x)")

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(conn, "alpha", [Migration(1, creates)])
        self.assertIs(caught.exception.__cause__, raised)
        self.assertIn("release of its savepoint then failed", str(caught.exception))
        self.assert_nothing_open_and_nothing_recorded(conn)

    def test_a_keyboard_interrupt_from_the_release_reaches_the_caller_with_nothing_open(
        self,
    ) -> None:
        raised = KeyboardInterrupt()

        class ReleaseInterrupted(sqlite3.Connection):
            def execute(self, sql, *args):  # type: ignore[override]
                if sql == "RELEASE apt_local_migration":
                    raise raised
                return super().execute(sql, *args)

        conn = sqlite3.connect(str(self.path), factory=ReleaseInterrupted)
        self.addCleanup(conn.close)

        def creates(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE t (x)")

        with self.assertRaises(KeyboardInterrupt) as caught:
            apply_migrations(conn, "alpha", [Migration(1, creates)])
        self.assertIs(caught.exception, raised)
        self.assert_nothing_open_and_nothing_recorded(conn)

    def test_a_ledger_insert_an_authorizer_denies_leaves_nothing_open_or_recorded(
        self,
    ) -> None:
        def denies_ledger_insert(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_INSERT and arg1 == LEDGER_TABLE:
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")

        self.conn.set_authorizer(denies_ledger_insert)
        try:
            with self.assertRaises(sqlite3.DatabaseError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertIn("not authorized", str(caught.exception))
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_rollback_that_fails_after_a_failure_is_reported_without_hiding_it(
        self,
    ) -> None:
        refused = sqlite3.OperationalError("the rollback was refused")
        failures: List[bool] = []

        class RollbackRefusedOnce(sqlite3.Connection):
            def execute(self, sql, *args):  # type: ignore[override]
                if sql == "ROLLBACK" and not failures:
                    failures.append(True)
                    raise refused
                return super().execute(sql, *args)

        conn = sqlite3.connect(str(self.path), factory=RollbackRefusedOnce)
        self.addCleanup(conn.close)
        clock_error = ValueError("the clock broke")

        def broken_clock() -> str:
            raise clock_error

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(conn, "alpha", creating(self.log, 1), clock=broken_clock)
        self.assertIs(caught.exception.__cause__, clock_error)
        self.assertIs(caught.exception.__context__, refused)
        self.assertIn("rolling back after it failed too", str(caught.exception))
        self.assertIn("may still be open", str(caught.exception))
        self.assertTrue(conn.in_transaction)
        conn.execute("ROLLBACK")
        self.assertEqual(schema_version(conn, "alpha"), 0)

    def test_a_raise_whose_rollback_an_authorizer_denies_says_its_transaction_may_be_open(
        self,
    ) -> None:
        boom = RuntimeError("boom")

        def denies_rollback(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "ROLLBACK":
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")
            raise boom

        self.conn.set_authorizer(denies_rollback)
        try:
            with self.assertRaises(MigrationTransactionError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates_then_raises)])
            self.assertTrue(self.conn.in_transaction)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertIs(caught.exception.__cause__, boom)
        self.assertIsInstance(caught.exception.__context__, MigrationTransactionError)
        self.assertIn("rolling back after it failed too", str(caught.exception))
        self.assertIn(MAY_STILL_BE_OPEN, str(caught.exception))
        self.conn.execute("ROLLBACK")
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_return_whose_release_and_rollback_an_authorizer_denies_says_it_may_be_open(
        self,
    ) -> None:
        def denies_release_and_rollback(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_SAVEPOINT and arg1 == "RELEASE":
                return sqlite3.SQLITE_DENY
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "ROLLBACK":
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")

        self.conn.set_authorizer(denies_release_and_rollback)
        try:
            with self.assertRaises(MigrationTransactionError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
            self.assertTrue(self.conn.in_transaction)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertIsInstance(caught.exception.__cause__, sqlite3.DatabaseError)
        self.assertIn("release of its savepoint then failed", str(caught.exception))
        self.assertIn(MAY_STILL_BE_OPEN, str(caught.exception))
        self.conn.execute("ROLLBACK")
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_an_authorizer_that_denies_delete_fails_every_migration_with_nothing_open(
        self,
    ) -> None:
        def denies_delete(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_DELETE:
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")

        self.conn.set_authorizer(denies_delete)
        try:
            with self.assertRaises(sqlite3.DatabaseError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertIn("not authorized", str(caught.exception))
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_migration_cannot_be_applied_on_a_read_only_connection(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1))
        reader = self.open_readonly(self.path)
        later: List[int] = []
        with self.assertRaises(sqlite3.OperationalError):
            apply_migrations(reader, "alpha", creating(later, 1, 2))
        self.assertEqual(later, [])
        self.assertEqual(schema_version(self.conn, "alpha"), 1)


class ReportsJournalModeOff(sqlite3.Connection):
    """A connection whose ``PRAGMA journal_mode`` read answers ``off``, for a
    SQLite that keeps its journal mode when asked for OFF (macOS's own build,
    under Python 3.9, which cannot turn its defensive setting off)."""

    def execute(self, sql, *args):  # type: ignore[override]
        if sql == "PRAGMA journal_mode":
            return super().execute("SELECT 'off'")
        return super().execute(sql, *args)


class JournalModeTests(MigrationTestCase):
    """What a found mark means under the caller's journal mode: under OFF,
    SQLite's rollback is undefined, so a found mark proves no commit."""

    def set_journal_mode(self, conn: sqlite3.Connection, mode: str) -> None:
        """Ask for ``mode``; a SQLite that refuses OFF keeps the mode it had."""
        conn.execute(f"PRAGMA journal_mode={mode}").fetchone()

    def connection_in_journal_mode_off(self) -> sqlite3.Connection:
        """A connection that asked for OFF and whose journal mode reads OFF:
        truly OFF where SQLite allows it."""
        conn = sqlite3.connect(str(self.path), factory=ReportsJournalModeOff)
        self.addCleanup(conn.close)
        self.set_journal_mode(conn, "OFF")
        return conn

    def apply_many_rows_then_raise(self, conn: sqlite3.Connection) -> None:
        """Migration 1 does nothing; migration 2 writes more than a two-page
        cache holds and raises; its own error reaches the caller."""
        conn.execute("PRAGMA cache_size=2")
        cause = RuntimeError("after many rows")

        def many_rows_then_raises(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE big (a)")
            for _ in range(300):
                c.execute("INSERT INTO big (a) VALUES (?)", ("x" * 500,))
            raise cause

        migrations = [Migration(1, lambda c: None), Migration(2, many_rows_then_raises)]
        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(conn, "alpha", migrations)
        self.assertIs(caught.exception, cause)
        self.assertEqual(schema_version(conn, "alpha"), 1)
        self.assertFalse(conn.in_transaction)

    def apply_commit_then_raise(self, conn: sqlite3.Connection) -> BaseException:
        cause = RuntimeError("after commit")

        def commits_then_raises(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE made (a)")
            c.commit()
            raise cause

        with self.assertRaises(Exception) as caught:
            apply_migrations(conn, "alpha", [Migration(1, commits_then_raises)])
        self.assertEqual(schema_version(conn, "alpha"), 0)
        self.assertFalse(conn.in_transaction)
        return caught.exception

    def apply_commit_then_return(self, conn: sqlite3.Connection) -> MigrationTransactionError:
        def commits(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE made (a)")
            c.commit()

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(conn, "alpha", [Migration(1, commits)])
        self.assertIn("release of its savepoint then failed", str(caught.exception))
        self.assertEqual(schema_version(conn, "alpha"), 0)
        self.assertEqual(mark_count(conn), 0)
        self.assertFalse(conn.in_transaction)
        return caught.exception

    def test_a_raise_after_many_rows_under_journal_mode_off_reaches_the_caller_as_itself(
        self,
    ) -> None:
        # The reviewer's reproduction, on a connection from open_database.
        # What is left of `big` is SQLite's to leave: its rollback is undefined.
        self.set_journal_mode(self.conn, "OFF")
        self.apply_many_rows_then_raise(self.conn)

    def test_a_raise_after_many_rows_under_journal_mode_delete_reaches_the_caller_as_itself(
        self,
    ) -> None:
        self.set_journal_mode(self.conn, "DELETE")
        self.apply_many_rows_then_raise(self.conn)
        self.assertNotIn("big", table_names(self.conn))

    def test_a_commit_then_raise_under_journal_mode_off_keeps_its_own_error(self) -> None:
        conn = self.connection_in_journal_mode_off()
        raised = self.apply_commit_then_raise(conn)
        self.assertIsInstance(raised, RuntimeError)
        self.assertEqual(str(raised), "after commit")
        # The found mark is deleted as cleanup all the same.
        self.assertEqual(mark_count(conn), 0)

    def test_a_commit_then_raise_under_journal_mode_delete_is_refused_from_its_error(
        self,
    ) -> None:
        self.set_journal_mode(self.conn, "DELETE")
        raised = self.apply_commit_then_raise(self.conn)
        self.assertIsInstance(raised, MigrationTransactionError)
        self.assertIsInstance(raised.__cause__, RuntimeError)
        self.assertIn("may still be in the database", str(raised))
        self.assertEqual(mark_count(self.conn), 0)

    def test_a_commit_then_raise_whose_journal_mode_read_is_denied_keeps_its_own_error(
        self,
    ) -> None:
        def deny_journal_mode(action, arg1, *_):
            if action == sqlite3.SQLITE_PRAGMA and arg1 == "journal_mode":
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        self.conn.set_authorizer(deny_journal_mode)
        try:
            raised = self.apply_commit_then_raise(self.conn)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertIsInstance(raised, RuntimeError)
        self.assertEqual(str(raised), "after commit")
        # A read of the mode that fails is a cleanup that failed: the mark stays.
        self.assertEqual(mark_count(self.conn), 1)

    def test_a_commit_then_return_under_journal_mode_off_says_only_that_the_release_failed(
        self,
    ) -> None:
        raised = self.apply_commit_then_return(self.connection_in_journal_mode_off())
        self.assertNotIn("may still be in the database", str(raised))
        self.assertIsInstance(raised.__cause__, sqlite3.OperationalError)

    def test_a_commit_then_return_under_journal_mode_delete_says_what_it_committed_may_remain(
        self,
    ) -> None:
        self.set_journal_mode(self.conn, "DELETE")
        raised = self.apply_commit_then_return(self.conn)
        self.assertIn("may still be in the database", str(raised))

if __name__ == "__main__":
    unittest.main()
