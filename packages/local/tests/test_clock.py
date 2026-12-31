"""The clock (apt_local.clock) and the time recorded for a migration."""
from __future__ import annotations

import sqlite3
import unittest
from datetime import datetime, timedelta, timezone
from typing import List, Optional
from unittest import mock

from apt_local.clock import utc_now
from apt_local.migrations import apply_migrations, migration_history, schema_version

from support import TemporaryDirectoryTestCase, recording, table_names

# The moment the tests give the clock's time source, written in a zone that is
# not UTC, and the string the clock must make of it.
MOMENT = datetime(2026, 1, 2, 8, 34, 5, 678901, tzinfo=timezone(timedelta(hours=5, minutes=30)))
MOMENT_IN_UTC = "2026-01-02T03:04:05.678901+00:00"


def time_source_at(moment: datetime):
    """Replace the time source ``apt_local.clock`` reads with one fixed at ``moment``.

    The source answers as ``datetime.now`` does: the moment in the zone asked
    for, or a naive local time when no zone is asked for.
    """

    def now(tz: Optional[timezone] = None) -> datetime:
        if tz is None:
            return moment.replace(tzinfo=None)
        return moment.astimezone(tz)

    source = mock.patch("apt_local.clock.datetime")
    started = source.start()
    started.now.side_effect = now
    return source


class UtcNowTests(unittest.TestCase):
    def test_the_clock_returns_a_string(self) -> None:
        self.assertIsInstance(utc_now(), str)

    def test_the_clocks_string_reads_as_a_utc_time(self) -> None:
        moment = datetime.fromisoformat(utc_now())
        self.assertIsNotNone(moment.tzinfo)
        self.assertEqual(moment.utcoffset(), timedelta(0))

    def test_the_clocks_string_ends_plus_00_00(self) -> None:
        self.assertTrue(utc_now().endswith("+00:00"))

    def test_the_clock_gives_the_present_time(self) -> None:
        source = time_source_at(MOMENT)
        self.addCleanup(source.stop)
        text = utc_now()
        self.assertEqual(text, MOMENT_IN_UTC)
        self.assertTrue(text.endswith("+00:00"))
        moment = datetime.fromisoformat(text)
        self.assertEqual(moment.utcoffset(), timedelta(0))
        self.assertEqual(moment, MOMENT)


class MigrationClockTests(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.conn = self.open(self.tmp / "store.db")
        self.log: List[int] = []

    def migrations(self, *numbers: int):
        return [recording(n, self.log, [f"CREATE TABLE step_{n} (a)"]) for n in numbers]

    def test_the_time_recorded_for_a_migration_is_the_callers_clock_value(self) -> None:
        fixed = "2026-01-02T03:04:05+00:00"
        apply_migrations(self.conn, "alpha", self.migrations(1), clock=lambda: fixed)
        self.assertEqual(migration_history(self.conn, "alpha"), [(1, fixed)])

    def test_each_migration_records_the_clock_value_of_its_own_turn(self) -> None:
        values = iter(
            [
                "2026-01-02T03:04:05+00:00",
                "2026-01-02T03:04:06.500000+00:00",
                "2026-01-02T03:04:07+00:00",
            ]
        )
        calls: List[str] = []

        def clock() -> str:
            calls.append(next(values))
            return calls[-1]

        apply_migrations(self.conn, "alpha", self.migrations(1, 2, 3), clock=clock)
        self.assertEqual(
            migration_history(self.conn, "alpha"),
            [
                (1, "2026-01-02T03:04:05+00:00"),
                (2, "2026-01-02T03:04:06.500000+00:00"),
                (3, "2026-01-02T03:04:07+00:00"),
            ],
        )
        self.assertEqual(len(calls), 3)

    def test_a_fixed_clock_gives_every_migration_of_one_call_the_same_time(self) -> None:
        fixed = "2026-01-02T03:04:05+00:00"
        apply_migrations(self.conn, "alpha", self.migrations(1, 2, 3), clock=lambda: fixed)
        self.assertEqual(
            migration_history(self.conn, "alpha"), [(1, fixed), (2, fixed), (3, fixed)]
        )

    def test_the_clock_is_not_read_for_a_migration_already_applied(self) -> None:
        apply_migrations(self.conn, "alpha", self.migrations(1, 2), clock=lambda: "first")
        calls: List[str] = []

        def clock() -> str:
            calls.append("second")
            return "second"

        apply_migrations(self.conn, "alpha", self.migrations(1, 2, 3), clock=clock)
        self.assertEqual(calls, ["second"])
        self.assertEqual(
            migration_history(self.conn, "alpha"), [(1, "first"), (2, "first"), (3, "second")]
        )

    def test_with_no_clock_given_the_helpers_clock_is_recorded(self) -> None:
        source = time_source_at(MOMENT)
        self.addCleanup(source.stop)
        apply_migrations(self.conn, "alpha", self.migrations(1))
        [(number, applied_at)] = migration_history(self.conn, "alpha")
        self.assertEqual(number, 1)
        self.assertEqual(applied_at, MOMENT_IN_UTC)
        self.assertTrue(applied_at.endswith("+00:00"))
        moment = datetime.fromisoformat(applied_at)
        self.assertEqual(moment.utcoffset(), timedelta(0))
        self.assertEqual(moment, MOMENT)

    def test_a_clock_that_raises_fails_the_migration_and_rolls_it_back(self) -> None:
        error = OSError("no clock")

        def clock() -> str:
            raise error

        with self.assertRaises(OSError) as raised:
            apply_migrations(self.conn, "alpha", self.migrations(1), clock=clock)
        self.assertIs(raised.exception, error)
        self.assertEqual(schema_version(self.conn, "alpha"), 0)
        self.assertEqual(table_names(self.conn), [])

    def test_a_clock_that_returns_something_other_than_text_is_refused(self) -> None:
        for value in (1767323045, None, "", datetime(2026, 1, 2, tzinfo=timezone.utc)):
            with self.subTest(value=value):
                with self.assertRaises(TypeError):
                    apply_migrations(self.conn, "alpha", self.migrations(1), clock=lambda: value)
                self.assertEqual(schema_version(self.conn, "alpha"), 0)
                self.assertEqual(table_names(self.conn), [])

    def test_a_value_from_the_helpers_clock_is_recorded_as_it_was_given(self) -> None:
        now = utc_now()
        apply_migrations(self.conn, "alpha", self.migrations(1), clock=lambda: now)
        self.assertEqual(migration_history(self.conn, "alpha"), [(1, now)])
        self.assertEqual(datetime.fromisoformat(migration_history(self.conn, "alpha")[0][1]).utcoffset(), timedelta(0))


if __name__ == "__main__":
    unittest.main()
