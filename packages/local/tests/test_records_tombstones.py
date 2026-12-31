"""Tombstoning and reviving records (apt_local.records)."""
from __future__ import annotations

import unittest
from unittest import mock

from apt_local import records

from support import T1, T2, T3, T4, StoreTestCase


class TombstoneTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put(content="one", now=T1)
        self.put(content="two", now=T2)
        self.record_id = self.record()["id"]

    def test_tombstone_sets_deleted_at_and_updated_at_to_now(self) -> None:
        records.tombstone(self.conn, self.record_id, T3)
        record = self.record()
        self.assertEqual(record["deleted_at"], T3)
        self.assertEqual(record["updated_at"], T3)

    def test_tombstone_leaves_the_content_and_the_version_rows(self) -> None:
        before = self.record()
        records.tombstone(self.conn, self.record_id, T3)
        after = self.record()
        for column in ("content", "content_hash", "size_bytes", "current_version", "seen_at"):
            with self.subTest(column=column):
                self.assertEqual(after[column], before[column])
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["content"] for row in rows], ["one", "two"])

    def test_tombstone_on_a_tombstoned_record_keeps_the_first_deleted_at(self) -> None:
        records.tombstone(self.conn, self.record_id, T3)
        records.tombstone(self.conn, self.record_id, T4)
        record = self.record()
        self.assertEqual(record["deleted_at"], T3)
        self.assertEqual(record["updated_at"], T3)

    def test_tombstone_on_an_unknown_id_changes_nothing_and_does_not_raise(self) -> None:
        self.assertEqual(records.tombstone(self.conn, "no-such-id", T3), 0)
        record = self.record()
        self.assertIsNone(record["deleted_at"])
        self.assertEqual(record["updated_at"], T2)

    def test_tombstone_returns_1_for_a_live_record_and_0_after(self) -> None:
        self.assertEqual(records.tombstone(self.conn, self.record_id, T3), 1)
        self.assertEqual(records.tombstone(self.conn, self.record_id, T4), 0)

    def test_tombstone_with_no_now_uses_the_package_clock(self) -> None:
        with mock.patch("apt_local.clock.utc_now", return_value=T4):
            records.tombstone(self.conn, self.record_id)
        self.assertEqual(self.record()["deleted_at"], T4)


class ReviveTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put(content="one", now=T1)
        self.put(content="two", now=T2)
        self.record_id = self.record()["id"]

    def test_revive_on_a_tombstoned_record_clears_deleted_at_and_sets_updated_at(self) -> None:
        records.tombstone(self.conn, self.record_id, T3)
        records.revive(self.conn, self.record_id, T4)
        record = self.record()
        self.assertIsNone(record["deleted_at"])
        self.assertEqual(record["updated_at"], T4)

    def test_revive_leaves_the_content_and_versions_and_returns_1(self) -> None:
        before = self.record()
        records.tombstone(self.conn, self.record_id, T3)
        self.assertEqual(records.revive(self.conn, self.record_id, T4), 1)
        after = self.record()
        for column in ("content", "content_hash", "size_bytes", "current_version", "seen_at"):
            with self.subTest(column=column):
                self.assertEqual(after[column], before[column])
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["content"] for row in rows], ["one", "two"])

    def test_revive_on_a_live_record_changes_nothing_and_returns_0(self) -> None:
        before = self.record()
        self.assertEqual(records.revive(self.conn, self.record_id, T4), 0)
        self.assertEqual(self.record(), before)

    def test_revive_on_an_unknown_id_returns_0(self) -> None:
        self.assertEqual(records.revive(self.conn, "no-such-id", T4), 0)

    def test_a_revived_record_is_returned_by_get_again(self) -> None:
        records.tombstone(self.conn, self.record_id, T3)
        self.assertEqual(records.get(self.conn, "p1", "doc"), [])
        records.revive(self.conn, self.record_id, T4)
        self.assertEqual([row["ref"] for row in records.get(self.conn, "p1", "doc")], ["a.md"])

    def test_revive_with_no_now_uses_the_package_clock(self) -> None:
        records.tombstone(self.conn, self.record_id, T3)
        with mock.patch("apt_local.clock.utc_now", return_value=T4):
            records.revive(self.conn, self.record_id)
        self.assertEqual(self.record()["updated_at"], T4)


class TombstoneMissingTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        for ref in ("a.md", "b.md", "c.md"):
            self.put(ref, now=T1)
        self.put("a.md", project_id="p2", now=T1)
        self.put("a.md", kind="memory", now=T1)
        self.put("z.md", kind="memory", now=T1)

    def test_it_tombstones_each_live_record_whose_ref_is_not_given(self) -> None:
        records.tombstone_missing(self.conn, "p1", "doc", ["a.md"], T2)
        self.assertEqual(self.record("b.md")["deleted_at"], T2)
        self.assertEqual(self.record("c.md")["deleted_at"], T2)
        self.assertEqual(self.record("b.md")["updated_at"], T2)

    def test_it_leaves_the_records_whose_refs_are_given(self) -> None:
        records.tombstone_missing(self.conn, "p1", "doc", ["a.md", "c.md"], T2)
        self.assertIsNone(self.record("a.md")["deleted_at"])
        self.assertIsNone(self.record("c.md")["deleted_at"])
        self.assertEqual(self.record("a.md")["updated_at"], T1)

    def test_it_leaves_the_records_of_other_projects_and_kinds(self) -> None:
        records.tombstone_missing(self.conn, "p1", "doc", [], T2)
        self.assertIsNone(self.record("a.md", project_id="p2")["deleted_at"])
        self.assertIsNone(self.record("a.md", kind="memory")["deleted_at"])
        self.assertIsNone(self.record("z.md", kind="memory")["deleted_at"])

    def test_it_returns_the_number_it_tombstoned(self) -> None:
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", ["a.md"], T2), 2)

    def test_with_no_refs_it_tombstones_every_live_record_of_the_project_and_kind(self) -> None:
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", [], T2), 3)
        self.assertEqual(records.live_refs(self.conn, "p1", "doc"), set())

    def test_it_neither_counts_nor_changes_a_record_already_tombstoned(self) -> None:
        records.tombstone(self.conn, self.record("b.md")["id"], T2)
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", ["a.md"], T3), 1)
        self.assertEqual(self.record("b.md")["deleted_at"], T2)
        self.assertEqual(self.record("c.md")["deleted_at"], T3)

    def test_with_every_ref_given_it_returns_0(self) -> None:
        refs = ["a.md", "b.md", "c.md", "never-stored.md"]
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", refs, T2), 0)
        self.assertEqual(records.live_refs(self.conn, "p1", "doc"), {"a.md", "b.md", "c.md"})

    def test_it_takes_more_refs_than_a_statement_takes_parameters(self) -> None:
        refs = ["a.md"] + [f"other-{n}.md" for n in range(40_000)]
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", refs, T2), 2)
        self.assertEqual(records.live_refs(self.conn, "p1", "doc"), {"a.md"})

    def test_it_takes_the_refs_as_any_iterable(self) -> None:
        refs = (ref for ref in ("a.md", "b.md"))
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", refs, T2), 1)
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "memory", {"z.md"}, T2), 1)

    def test_a_project_of_none_is_the_records_of_no_project(self) -> None:
        self.put("g1.md", project_id=None, kind="memory", now=T1)
        self.put("g2.md", project_id="", kind="memory", now=T1)
        self.assertEqual(records.tombstone_missing(self.conn, None, "memory", ["g1.md"], T2), 1)
        self.assertEqual(records.live_refs(self.conn, None, "memory"), {"g1.md"})
        self.assertIsNone(self.record("z.md", kind="memory")["deleted_at"])

    def test_with_no_now_every_record_gets_the_package_clocks_time(self) -> None:
        with mock.patch("apt_local.clock.utc_now", return_value=T4):
            records.tombstone_missing(self.conn, "p1", "doc", [])
        self.assertEqual(
            {self.record(ref)["deleted_at"] for ref in ("a.md", "b.md", "c.md")}, {T4}
        )


if __name__ == "__main__":
    unittest.main()
