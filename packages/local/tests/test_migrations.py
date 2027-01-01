"""Numbered migrations per namespace (apt_local.migrations)."""
from __future__ import annotations

import sqlite3
import threading
import unittest
from pathlib import Path
from typing import Callable, Dict, List

from apt_local.database import open_database
from apt_local.migrations import (
    LEDGER_TABLE,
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
STILL_HOLDS = "is still in it, uncommitted, and the caller must roll it back or commit it"


def apply_migrations(conn: sqlite3.Connection, namespace, migrations, **kwargs) -> List[int]:
    """``apply_migrations``, checking on every call in this module that a
    ``MigrationTransactionError`` says its transaction may still be open when,
    and only when, the helper left one open: never with no transaction open,
    and always when a connection that had none before has one after. One that
    says so says what the transaction holds, and never that anything was or
    was not recorded."""
    had_one = conn.in_transaction
    try:
        return helpers_apply_migrations(conn, namespace, migrations, **kwargs)
    except MigrationTransactionError as err:
        says_open = MAY_STILL_BE_OPEN in str(err)
        if says_open and not conn.in_transaction:
            raise AssertionError(f"says a transaction may be open, with none open: {err}") from err
        if not had_one and conn.in_transaction and not says_open:
            raise AssertionError(f"leaves a transaction open without saying so: {err}") from err
        if says_open and ("recorded" in str(err) or STILL_HOLDS not in str(err)):
            raise AssertionError(f"says what was recorded with a transaction open: {err}") from err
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
        self.assertEqual(table_names(self.conn), [LEDGER_TABLE, "step_1", "step_2", "step_3"])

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
        self.assertEqual(table_names(self.conn), [LEDGER_TABLE, "step_1"])
        self.conn.close()
        self.assertEqual(table_names(self.plain(self.path)), [LEDGER_TABLE, "step_1"])

    def test_a_raise_under_exclusive_locking_leaves_no_transaction_open(self) -> None:
        self.conn.execute("PRAGMA locking_mode=EXCLUSIVE")
        error = RuntimeError("stop")
        with self.assertRaises(RuntimeError) as raised:
            apply_migrations(self.conn, "alpha", [failing(1, error, ["CREATE TABLE u (a)"])])
        self.assertIs(raised.exception, error)
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)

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
        self.assertEqual(table_names(after), [LEDGER_TABLE, "notes"])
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
        self.assertEqual(table_names(after), [LEDGER_TABLE, "step_1", "step_2"])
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

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_raises)])
        self.assertEqual(str(caught.exception), "after commit")
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertIsNone(caught.exception.__cause__)
        self.assertIsNone(caught.exception.__context__)
        self.assertFalse(self.conn.in_transaction)
        # The commit kept the ledger table made in its transaction, with no row.
        self.assertEqual(table_names(self.conn), [LEDGER_TABLE, "made"])
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)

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
        self.assertEqual(table_names(reopened), [LEDGER_TABLE, "step_1", "step_2", "step_3"])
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
        self.assertEqual(seen_by_another_connection, [(1, [LEDGER_TABLE, "step_1"])])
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
        self.assertIn("release of its savepoint then failed", str(caught.exception))
        self.assertIn("anything already committed is not undone", str(caught.exception))
        self.assertNotIn("may still be in the database", str(caught.exception))
        self.assertIsInstance(caught.exception.__cause__, sqlite3.OperationalError)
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

    def test_a_migration_that_commits_then_raises_keeps_its_own_error(self) -> None:
        cause = RuntimeError("after commit")

        def commits_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.commit()
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_raises)])
        self.assertIs(caught.exception, cause)
        self.assertIsNone(caught.exception.__cause__)
        self.assertIsNone(caught.exception.__context__)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertEqual(ledger_row_count(self.conn), 0)
        # What the migration committed is not undone.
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

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_looks)])
        self.assertNotIsInstance(caught.exception, MigrationTransactionError)
        self.assertEqual(seen, [(0, [])])
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertFalse(self.conn.in_transaction)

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

    def test_a_commit_then_raise_with_the_file_locked_keeps_its_own_error(self) -> None:
        conn = sqlite3.connect(str(self.path), timeout=0.05)
        self.addCleanup(conn.close)
        blocker = sqlite3.connect(str(self.path), timeout=0.05, isolation_level=None)
        self.addCleanup(blocker.close)
        cause = RuntimeError("after commit, with the file locked")

        def commits_then_raises_while_locked(c: sqlite3.Connection) -> None:
            c.commit()
            blocker.execute("BEGIN IMMEDIATE")
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(conn, "alpha", [Migration(1, commits_then_raises_while_locked)])
        self.assertIs(caught.exception, cause)
        self.assertIsNone(caught.exception.__cause__)
        self.assertIsNone(caught.exception.__context__)
        self.assertFalse(conn.in_transaction)
        blocker.execute("ROLLBACK")
        self.assertEqual(schema_version(conn, "alpha"), 0)
        self.assertEqual(migration_history(conn, "alpha"), [])
        self.assertEqual(ledger_row_count(conn), 0)
        self.assertEqual(apply_migrations(conn, "alpha", creating(self.log, 1)), [1])
        self.assertEqual([n for n, _ in migration_history(conn, "alpha")], [1])

    def test_a_migration_that_commits_writes_then_raises_keeps_its_own_error(self) -> None:
        cause = RuntimeError("after commit and a write")

        def commits_writes_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE made (a)")
            conn.commit()
            conn.execute("INSERT INTO made (a) VALUES (1)")
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_writes_then_raises)])
        self.assertIs(caught.exception, cause)
        self.assertIsNone(caught.exception.__cause__)
        self.assertIsNone(caught.exception.__context__)
        # The row it left open after its commit is rolled back.
        self.assertEqual(self.conn.execute("SELECT count(*) FROM made").fetchone()[0], 0)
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
        # It committed, but not the helper's transaction: the ledger table is
        # not left, only the migration's own table.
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
        self.assertIn("the helper runs ROLLBACK when a transaction is still open", text)
        self.assertIn("anything already committed is not undone", text)
        self.assertNotIn("is rolled back", text)
        # No claim either way about a commit: "recorded nothing" is about
        # this attempt's ledger row, never about what the migration committed.
        self.assertNotIn("committed nothing", text)
        self.assertNotIn("nothing was committed", text)
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        # The ledger table was made in the rolled-back transaction: none is left.
        self.assertNotIn(LEDGER_TABLE, table_names(self.conn))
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
        self.assertIn("the helper runs ROLLBACK when a transaction is still open", text)
        self.assertIn("anything already committed is not undone", text)
        self.assertNotIn("is rolled back", text)
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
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
                pending.close()
        self.assertEqual(
            [type(applied_at) for _, _, applied_at in ledger_rows(self.conn)], [str, str]
        )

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

    def test_a_commit_then_raise_raced_by_another_connection_keeps_its_own_error(self) -> None:
        cause = RuntimeError("A failed after its commit")

        def raises() -> None:
            raise cause

        outcome = self.race(raises)
        self.assertIs(outcome["a"], cause)
        self.assertIsNone(cause.__cause__)
        self.assertIsNone(cause.__context__)
        self.assertEqual(outcome["b"], [1])
        rows = ledger_rows(self.conn)
        self.assertEqual([(ns, v) for ns, v, _ in rows], [("ns", 1)])
        self.assertIsInstance(rows[0][2], str)
        self.assertEqual(table_names(self.conn), ["a_made", LEDGER_TABLE, "b_made"])

    def test_a_commit_then_return_raced_by_another_connection_is_a_failed_release(self) -> None:
        outcome = self.race(lambda: None)
        self.assertIsInstance(outcome["a"], MigrationTransactionError)
        self.assertIn("release of its savepoint then failed", str(outcome["a"]))
        self.assertNotIn("may still be in the database", str(outcome["a"]))
        self.assertEqual(outcome["b"], [1])
        rows = ledger_rows(self.conn)
        self.assertEqual([(ns, v) for ns, v, _ in rows], [("ns", 1)])
        self.assertIsInstance(rows[0][2], str)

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

    def test_a_migration_that_releases_the_savepoint_is_refused_for_what_was_seen(self) -> None:
        def releases_then_returns(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE z (a)")
            conn.execute("RELEASE apt_local_migration")

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, releases_then_returns)])
        text = str(caught.exception)
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn(
            "for example because the migration committed, rolled back, ran executescript "
            "or released it",
            text,
        )
        self.assertNotIn("ended the transaction", text)
        self.assertIn("anything already committed is not undone", text)
        self.assertNotIn("may still be in the database", text)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(migration_history(self.conn, "alpha"), [])
        self.assertNotIn("z", table_names(self.conn))
        self.assertFalse(self.conn.in_transaction)

    def test_a_commit_then_a_reopened_savepoint_then_a_raise_keeps_its_own_error(self) -> None:
        cause = RuntimeError("after reopening the savepoint")

        def commits_reopens_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")
            conn.commit()
            conn.execute("SAVEPOINT apt_local_migration")
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_reopens_then_raises)])
        self.assertIs(caught.exception, cause)
        self.assertIsNone(caught.exception.__cause__)
        self.assertIsNone(caught.exception.__context__)
        self.assertEqual(ledger_row_count(self.conn), 0)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_commit_then_a_reopened_savepoint_then_a_failing_clock_records_nothing(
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
        self.assertEqual(ledger_row_count(self.conn), 0)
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
        self.assertIn("the helper's ROLLBACK then raised", str(caught.exception))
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
        # The rollback's failure, the authorizer's refusal, is its context.
        self.assertIsInstance(caught.exception.__context__, sqlite3.DatabaseError)
        self.assertNotIsInstance(caught.exception.__context__, MigrationTransactionError)
        self.assertIn("the helper's ROLLBACK then raised", str(caught.exception))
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
        self.assertIn("migration 1 of namespace 'alpha' returned", str(caught.exception))
        self.assertIn(MAY_STILL_BE_OPEN, str(caught.exception))
        self.conn.execute("ROLLBACK")
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_release_error_left_open_names_the_release_the_rollback_and_what_it_holds(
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
                apply_migrations(self.conn, "a", [Migration(1, creates)])
            self.assertTrue(self.conn.in_transaction)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        text = str(caught.exception)
        self.assertIn("migration 1 of namespace 'a' returned", text)
        self.assertIn("release of its savepoint then failed", text)
        self.assertIn("anything already committed is not undone", text)
        self.assertIn("the helper's ROLLBACK then raised DatabaseError(", text)
        self.assertIn(MAY_STILL_BE_OPEN, text)
        self.assertIn(STILL_HOLDS, text)
        self.assertNotIn("recorded nothing", text)
        self.conn.execute("ROLLBACK")
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_commit_and_rollback_an_authorizer_denies_leave_the_ledger_row_uncommitted(
        self,
    ) -> None:
        def denies_commit_and_rollback(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_TRANSACTION and arg1 in ("COMMIT", "ROLLBACK"):
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (x)")

        self.conn.set_authorizer(denies_commit_and_rollback)
        try:
            with self.assertRaises(MigrationTransactionError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
            self.assertTrue(self.conn.in_transaction)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        text = str(caught.exception)
        self.assertIsInstance(caught.exception.__cause__, sqlite3.DatabaseError)
        self.assertIn("the helper's ROLLBACK then raised", text)
        self.assertIn(MAY_STILL_BE_OPEN, text)
        self.assertIn(STILL_HOLDS, text)
        self.assertNotIn("recorded nothing", text)
        # The ledger row is in the open transaction, and the caller's commit keeps it.
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.conn.commit()
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.assertEqual([version for version, _ in migration_history(self.conn, "alpha")], [1])
        self.assertIn("t", table_names(self.conn))

    def test_an_interrupt_from_the_rollback_after_a_raise_reaches_the_caller(self) -> None:
        interrupt = KeyboardInterrupt("ctrl-c during rollback")

        class InterruptedAfterRollback(sqlite3.Connection):
            def execute(self, sql, *args):  # type: ignore[override]
                cursor = super().execute(sql, *args)
                if sql == "ROLLBACK":
                    # Where Python delivers a SIGINT pending during the rollback.
                    raise interrupt
                return cursor

        conn = sqlite3.connect(str(self.path), factory=InterruptedAfterRollback)
        self.addCleanup(conn.close)
        boom = RuntimeError("boom")

        def creates_then_raises(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")
            raise boom

        with self.assertRaises(KeyboardInterrupt) as caught:
            apply_migrations(conn, "alpha", [Migration(1, creates_then_raises)])
        self.assertIs(caught.exception, interrupt)
        self.assertIs(caught.exception.__context__, boom)
        self.assertFalse(conn.in_transaction)
        self.assertEqual(schema_version(conn, "alpha"), 0)

    def test_an_interrupt_whose_rollback_an_authorizer_denies_reaches_the_caller_as_itself(
        self,
    ) -> None:
        interrupt = KeyboardInterrupt()

        def denies_rollback(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "ROLLBACK":
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates_then_interrupted(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")
            raise interrupt

        self.conn.set_authorizer(denies_rollback)
        try:
            with self.assertRaises(KeyboardInterrupt) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates_then_interrupted)])
            self.assertTrue(self.conn.in_transaction)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertIs(caught.exception, interrupt)
        self.assertEqual(str(caught.exception), "")
        # The rollback's failure, the authorizer's refusal, is its context.
        self.assertIsInstance(caught.exception.__context__, sqlite3.DatabaseError)
        self.conn.execute("ROLLBACK")
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_migration_that_succeeds_with_only_rollback_denied_is_applied(self) -> None:
        def denies_rollback(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "ROLLBACK":
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")

        self.conn.set_authorizer(denies_rollback)
        try:
            applied = apply_migrations(self.conn, "alpha", [Migration(1, creates)])
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertEqual(applied, [1])
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.assertIn("t", table_names(self.conn))

    def test_a_raise_whose_rollback_is_interrupted_yet_closed_reaches_the_caller_itself(
        self,
    ) -> None:
        mine = ValueError("mine")

        def interrupts_its_rollback(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")
            conn.execute("INSERT INTO t VALUES (1)")
            conn.set_progress_handler(lambda: 1, 3)
            raise mine

        try:
            with self.assertRaises(ValueError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, interrupts_its_rollback)])
            self.assertFalse(self.conn.in_transaction)
        finally:
            self.conn.set_progress_handler(None, 0)
        self.assertIs(caught.exception, mine)
        context = caught.exception.__context__
        self.assertTrue(context is None or isinstance(context, sqlite3.OperationalError))
        self.assert_nothing_open_and_nothing_recorded(self.conn)

    def test_a_commit_that_is_interrupted_may_leave_the_attempt_committed(self) -> None:
        committing: List[bool] = []

        def sees_commit(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "COMMIT":
                committing.append(True)
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")

        self.conn.set_authorizer(sees_commit)
        self.conn.set_progress_handler(lambda: 1 if committing else 0, 3)
        try:
            with self.assertRaises(sqlite3.OperationalError):
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
            self.assertFalse(self.conn.in_transaction)
        finally:
            self.conn.set_progress_handler(None, 0)
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        fresh = self.open(self.path)
        # Committed whole or not at all, as SQLite decided: the ledger and the
        # table agree, and schema_version tells the caller which.
        self.assertIn(schema_version(fresh, "alpha"), (0, 1))
        self.assertEqual(schema_version(fresh, "alpha") == 1, "t" in table_names(fresh))

    def test_a_race_whose_rollback_is_denied_says_no_migration_ran_or_failed(self) -> None:
        other = self.open(self.path)
        ran: List[str] = []

        def creates(conn: sqlite3.Connection) -> None:
            ran.append("ran")
            conn.execute("CREATE TABLE t (a)")

        def denies_rollback_and_races(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "ROLLBACK":
                return sqlite3.SQLITE_DENY
            if action == sqlite3.SQLITE_TRANSACTION and arg1 == "BEGIN" and not ran:
                # Another connection applies migration 1 before this one's lock.
                self.assertEqual(apply_migrations(other, "alpha", [Migration(1, creates)]), [1])
            return sqlite3.SQLITE_OK

        self.conn.set_authorizer(denies_rollback_and_races)
        try:
            with self.assertRaises(MigrationTransactionError) as caught:
                apply_migrations(self.conn, "alpha", [Migration(1, creates)])
            self.assertTrue(self.conn.in_transaction)
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        text = str(caught.exception)
        self.assertEqual(ran, ["ran"])
        self.assertIsInstance(caught.exception.__cause__, sqlite3.DatabaseError)
        self.assertIn("the helper's ROLLBACK then raised", text)
        self.assertIn(MAY_STILL_BE_OPEN, text)
        self.assertIn(STILL_HOLDS, text)
        self.assertNotIn("failed", text)
        self.assertNotIn(" ran", text)
        self.conn.execute("ROLLBACK")
        self.assertFalse(self.conn.in_transaction)
        self.assertEqual(schema_version(self.conn, "alpha"), 1)

    def test_an_authorizer_that_denies_delete_does_not_fail_a_migration(self) -> None:
        def denies_delete(action: int, arg1, arg2, db_name, trigger) -> int:
            if action == sqlite3.SQLITE_DELETE:
                return sqlite3.SQLITE_DENY
            return sqlite3.SQLITE_OK

        def creates(conn: sqlite3.Connection) -> None:
            conn.execute("CREATE TABLE t (a)")

        self.conn.set_authorizer(denies_delete)
        try:
            applied = apply_migrations(self.conn, "alpha", [Migration(1, creates)])
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertEqual(applied, [1])
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.assertFalse(self.conn.in_transaction)

    def test_the_helper_touches_only_sqlite_master_and_the_ledger_and_reads_no_pragma(
        self,
    ) -> None:
        seen: List[tuple] = []

        def records_every_action(action: int, arg1, arg2, db_name, trigger) -> int:
            seen.append((action, arg1, arg2))
            return sqlite3.SQLITE_OK

        self.conn.set_authorizer(records_every_action)
        try:
            applied = apply_migrations(self.conn, "alpha", [Migration(1, lambda conn: None)])
        finally:
            # Python 3.9 cannot clear an authorizer with None: allow all.
            self.conn.set_authorizer(lambda *_: sqlite3.SQLITE_OK)
        self.assertEqual(applied, [1])
        tables = {
            arg1
            for action, arg1, _ in seen
            if action in (sqlite3.SQLITE_READ, sqlite3.SQLITE_INSERT, sqlite3.SQLITE_CREATE_TABLE)
        }
        self.assertEqual(tables, {"sqlite_master", LEDGER_TABLE})
        actions = {action for action, _, _ in seen}
        self.assertNotIn(sqlite3.SQLITE_PRAGMA, actions)
        self.assertNotIn(sqlite3.SQLITE_DELETE, actions)
        self.assertNotIn(sqlite3.SQLITE_DROP_TABLE, actions)
        self.assertEqual(
            {arg1 for action, arg1, _ in seen if action == sqlite3.SQLITE_SAVEPOINT},
            {"BEGIN", "RELEASE"},
        )
        self.assertEqual(
            {arg1 for action, arg1, _ in seen if action == sqlite3.SQLITE_TRANSACTION},
            {"BEGIN", "COMMIT"},
        )

    def test_a_migration_cannot_be_applied_on_a_read_only_connection(self) -> None:
        apply_migrations(self.conn, "alpha", creating(self.log, 1))
        reader = self.open_readonly(self.path)
        later: List[int] = []
        with self.assertRaises(sqlite3.OperationalError):
            apply_migrations(reader, "alpha", creating(later, 1, 2))
        self.assertEqual(later, [])
        self.assertEqual(schema_version(self.conn, "alpha"), 1)


class JournalModeOffTests(MigrationTestCase):
    """Under a caller's ``PRAGMA journal_mode=OFF`` SQLite's rollback is
    undefined; the helper does not treat it apart, and its errors promise
    nothing about what the rollback left."""

    def set_journal_mode(self, mode: str) -> None:
        """Ask for ``mode``; a SQLite that refuses OFF keeps the mode it had."""
        self.conn.execute(f"PRAGMA journal_mode={mode}").fetchone()

    def apply_many_rows_then_raise(self) -> None:
        """Migration 1 does nothing; migration 2 writes more than a two-page
        cache holds and raises; its own error reaches the caller."""
        self.conn.execute("PRAGMA cache_size=2")
        cause = RuntimeError("after many rows")

        def many_rows_then_raises(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE big (a)")
            for _ in range(300):
                c.execute("INSERT INTO big (a) VALUES (?)", ("x" * 500,))
            raise cause

        migrations = [Migration(1, lambda c: None), Migration(2, many_rows_then_raises)]
        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", migrations)
        self.assertIs(caught.exception, cause)
        self.assertIsNone(cause.__cause__)
        self.assertIsNone(cause.__context__)
        self.assertEqual(schema_version(self.conn, "alpha"), 1)
        self.assertFalse(self.conn.in_transaction)

    def apply_commit_then_raise(self) -> None:
        cause = RuntimeError("after commit")

        def commits_then_raises(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE made (a)")
            c.commit()
            raise cause

        with self.assertRaises(RuntimeError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits_then_raises)])
        self.assertIs(caught.exception, cause)
        self.assertIsNone(cause.__cause__)
        self.assertIsNone(cause.__context__)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def apply_commit_then_return(self) -> None:
        def commits(c: sqlite3.Connection) -> None:
            c.execute("CREATE TABLE made (a)")
            c.commit()

        with self.assertRaises(MigrationTransactionError) as caught:
            apply_migrations(self.conn, "alpha", [Migration(1, commits)])
        text = str(caught.exception)
        self.assertIn("release of its savepoint then failed", text)
        self.assertNotIn("may still be in the database", text)
        self.assertNotIn("is rolled back", text)
        self.assertIsInstance(caught.exception.__cause__, sqlite3.OperationalError)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertFalse(self.conn.in_transaction)

    def test_a_raise_after_many_rows_under_journal_mode_off_reaches_the_caller_as_itself(
        self,
    ) -> None:
        # What is left of `big` is SQLite's to leave: its rollback is undefined.
        self.set_journal_mode("OFF")
        self.apply_many_rows_then_raise()

    def test_a_raise_after_many_rows_under_journal_mode_delete_reaches_the_caller_as_itself(
        self,
    ) -> None:
        self.set_journal_mode("DELETE")
        self.apply_many_rows_then_raise()
        self.assertNotIn("big", table_names(self.conn))

    def test_a_commit_then_raise_under_journal_mode_off_keeps_its_own_error(self) -> None:
        self.set_journal_mode("OFF")
        self.apply_commit_then_raise()

    def test_a_commit_then_raise_under_journal_mode_delete_keeps_its_own_error(self) -> None:
        self.set_journal_mode("DELETE")
        self.apply_commit_then_raise()

    def test_a_commit_then_return_under_journal_mode_off_says_only_that_the_release_failed(
        self,
    ) -> None:
        self.set_journal_mode("OFF")
        self.apply_commit_then_return()

    def test_a_commit_then_return_under_journal_mode_delete_says_only_that_the_release_failed(
        self,
    ) -> None:
        self.set_journal_mode("DELETE")
        self.apply_commit_then_return()


if __name__ == "__main__":
    unittest.main()
