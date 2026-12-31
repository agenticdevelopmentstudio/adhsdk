"""Inserting, refreshing, versioning and reviving a record (apt_local.records.upsert)."""
from __future__ import annotations

import unittest
import uuid
from unittest import mock

from apt_local import records

from support import T1, T2, T3, T4, StoreTestCase


class InsertedTests(StoreTestCase):
    def test_a_new_key_returns_inserted(self) -> None:
        self.assertEqual(self.put(now=T1), "inserted")

    def test_the_inserted_record_has_a_36_character_uuid_id(self) -> None:
        self.put(now=T1)
        record_id = self.record()["id"]
        self.assertEqual(len(record_id), 36)
        self.assertEqual(str(uuid.UUID(record_id)), record_id)

    def test_the_inserted_record_is_private_draft_version_1_and_live(self) -> None:
        self.put(now=T1)
        record = self.record()
        self.assertEqual(record["visibility"], "private")
        self.assertEqual(record["stage"], "draft")
        self.assertEqual(record["current_version"], 1)
        self.assertIsNone(record["deleted_at"])

    def test_the_inserted_record_has_created_seen_and_updated_equal_to_now(self) -> None:
        self.put(now=T2)
        record = self.record()
        self.assertEqual(record["created_at"], T2)
        self.assertEqual(record["seen_at"], T2)
        self.assertEqual(record["updated_at"], T2)

    def test_the_inserted_record_has_one_version_row_with_its_own_uuid(self) -> None:
        self.put(now=T1)
        record = self.record()
        rows = records.versions(self.conn, record["id"])
        self.assertEqual([row["version"] for row in rows], [1])
        version_id = rows[0]["id"]
        self.assertEqual(len(version_id), 36)
        self.assertEqual(str(uuid.UUID(version_id)), version_id)
        self.assertNotEqual(version_id, record["id"])
        self.assertEqual(rows[0]["document_id"], record["id"])
        self.assertEqual(rows[0]["created_at"], T1)

    def test_the_inserted_record_keeps_every_value_given(self) -> None:
        self.put(
            now=T1,
            title="A title",
            frontmatter={"tags": ["x"]},
            occurred_at="2025-05-01T00:00:00+00:00",
            changed_at="2025-05-02T00:00:00+00:00",
            origin_uri="file:///a.md",
            origin_rev="abc123",
            collector="docs",
            layer="derived",
        )
        record = self.record()
        self.assertEqual(record["title"], "A title")
        self.assertEqual(record["frontmatter"], {"tags": ["x"]})
        self.assertEqual(record["occurred_at"], "2025-05-01T00:00:00+00:00")
        self.assertEqual(record["changed_at"], "2025-05-02T00:00:00+00:00")
        self.assertEqual(record["origin_uri"], "file:///a.md")
        self.assertEqual(record["origin_rev"], "abc123")
        self.assertEqual(record["collector"], "docs")
        self.assertEqual(record["layer"], "derived")
        self.assertEqual(record["project_id"], "p1")
        self.assertEqual(record["kind"], "doc")
        self.assertEqual(record["ref"], "a.md")

    def test_the_layer_is_raw_when_none_is_given(self) -> None:
        self.put()
        self.assertEqual(self.record()["layer"], "raw")

    def test_the_same_ref_under_another_project_or_kind_is_a_separate_record(self) -> None:
        self.assertEqual(self.put(project_id="p1", kind="doc"), "inserted")
        self.assertEqual(self.put(project_id="p2", kind="doc"), "inserted")
        self.assertEqual(self.put(project_id="p1", kind="memory"), "inserted")
        ids = {row["id"] for row in records.get(self.conn)}
        self.assertEqual(len(ids), 3)

    def test_frontmatter_of_none_or_an_empty_dict_is_stored_as_an_empty_object(self) -> None:
        self.put("none.md")
        self.put("empty.md", frontmatter={})
        stored = [
            row["frontmatter"]
            for row in self.conn.execute("SELECT frontmatter FROM records ORDER BY ref")
        ]
        self.assertEqual(stored, ["{}", "{}"])
        self.assertEqual(self.record("none.md")["frontmatter"], {})

    def test_a_project_of_none_is_stored_as_the_empty_string(self) -> None:
        self.put(project_id=None, kind="memory", ref="m.md")
        self.assertEqual(self.record("m.md", project_id="", kind="memory")["project_id"], "")


class UnchangedTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put(
            now=T1,
            title="First",
            frontmatter={"n": 1},
            occurred_at="o1",
            changed_at="c1",
            origin_uri="u1",
            origin_rev="r1",
            collector="first-collector",
        )
        self.before = self.record()

    def test_the_same_content_again_returns_unchanged(self) -> None:
        self.assertEqual(self.put(now=T2), "unchanged")

    def test_unchanged_adds_no_version_and_keeps_current_version_and_updated_at(self) -> None:
        self.put(now=T2)
        record = self.record()
        self.assertEqual(self.count("record_versions"), 1)
        self.assertEqual(record["current_version"], 1)
        self.assertEqual(record["updated_at"], T1)
        self.assertEqual(record["created_at"], T1)
        self.assertEqual(record["id"], self.before["id"])

    def test_unchanged_moves_seen_at_to_now(self) -> None:
        self.put(now=T2)
        self.assertEqual(self.record()["seen_at"], T2)

    def test_unchanged_takes_the_new_title_frontmatter_times_and_origin(self) -> None:
        self.put(
            now=T2,
            title="Second",
            frontmatter={"n": 2},
            occurred_at="o2",
            changed_at="c2",
            origin_uri="u2",
            origin_rev="r2",
        )
        record = self.record()
        self.assertEqual(record["title"], "Second")
        self.assertEqual(record["frontmatter"], {"n": 2})
        self.assertEqual(record["occurred_at"], "o2")
        self.assertEqual(record["changed_at"], "c2")
        self.assertEqual(record["origin_uri"], "u2")
        self.assertEqual(record["origin_rev"], "r2")

    def test_unchanged_keeps_the_collector_that_wrote_the_content(self) -> None:
        self.put(now=T2, collector="second-collector")
        self.assertEqual(self.record()["collector"], "first-collector")

    def test_a_title_only_change_then_the_same_content_again_adds_no_version(self) -> None:
        self.assertEqual(self.put(now=T2, title="Second"), "unchanged")
        self.assertEqual(self.put(now=T3, title="Second"), "unchanged")
        self.assertEqual(self.count("record_versions"), 1)
        version = records.versions(self.conn, self.before["id"])[0]
        self.assertEqual(version["title"], "First")


class UpdatedTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put(content="one", now=T1, title="First", collector="first-collector")
        self.record_id = self.record()["id"]

    def test_different_content_returns_updated(self) -> None:
        self.assertEqual(self.put(content="two", now=T2), "updated")

    def test_updated_adds_the_next_version_and_current_version_equals_it(self) -> None:
        self.put(content="two", now=T2)
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["version"] for row in rows], [1, 2])
        self.assertEqual(self.record()["current_version"], 2)
        self.assertEqual(rows[1]["created_at"], T2)
        self.assertEqual(rows[1]["document_id"], self.record_id)
        self.assertNotEqual(rows[1]["id"], rows[0]["id"])

    def test_updated_takes_the_new_content_hash_size_collector_and_times(self) -> None:
        self.put(content="two!", now=T2, collector="second-collector")
        record = self.record()
        first = records.versions(self.conn, self.record_id)[0]
        self.assertEqual(record["content"], "two!")
        self.assertNotEqual(record["content_hash"], first["content_hash"])
        self.assertEqual(record["size_bytes"], 4)
        self.assertEqual(record["collector"], "second-collector")
        self.assertEqual(record["seen_at"], T2)
        self.assertEqual(record["updated_at"], T2)

    def test_updated_keeps_the_id_and_created_at(self) -> None:
        self.put(content="two", now=T2)
        record = self.record()
        self.assertEqual(record["id"], self.record_id)
        self.assertEqual(record["created_at"], T1)

    def test_the_earlier_version_still_holds_the_earlier_content(self) -> None:
        self.put(content="two", now=T2, title="Second")
        first = records.versions(self.conn, self.record_id)[0]
        self.assertEqual(first["content"], "one")
        self.assertEqual(first["title"], "First")
        self.assertEqual(first["created_at"], T1)

    def test_several_updates_number_the_versions_1_2_3(self) -> None:
        self.put(content="two", now=T2)
        self.put(content="three", now=T3)
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["version"] for row in rows], [1, 2, 3])
        self.assertEqual([row["content"] for row in rows], ["one", "two", "three"])
        self.assertEqual(self.record()["current_version"], 3)

    def test_going_back_to_an_earlier_content_is_a_new_version(self) -> None:
        self.put(content="two", now=T2)
        self.assertEqual(self.put(content="one", now=T3), "updated")
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["content"] for row in rows], ["one", "two", "one"])

    def test_the_next_version_is_one_above_the_highest_row_whatever_current_version_says(self) -> None:
        self.put(content="two", now=T2)
        self.conn.execute("UPDATE records SET current_version = 1 WHERE id = ?", (self.record_id,))
        self.put(content="three", now=T3)
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["version"] for row in rows], [1, 2, 3])
        self.assertEqual(self.record()["current_version"], 3)

    def test_the_next_version_is_one_above_the_highest_row_when_a_row_is_missing(self) -> None:
        self.put(content="two", now=T2)
        self.conn.execute(
            "DELETE FROM record_versions WHERE document_id = ? AND version = 1", (self.record_id,)
        )
        self.put(content="three", now=T3)
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["version"] for row in rows], [2, 3])


class RevivedTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put(content="one", now=T1)
        self.record_id = self.record()["id"]
        records.tombstone(self.conn, self.record_id, T2)

    def test_the_same_content_for_a_tombstoned_record_returns_revived(self) -> None:
        self.assertEqual(self.put(content="one", now=T3), "revived")
        self.assertIsNone(self.record()["deleted_at"])
        self.assertEqual(self.count("record_versions"), 1)
        self.assertEqual(self.record()["current_version"], 1)

    def test_different_content_for_a_tombstoned_record_returns_revived(self) -> None:
        self.assertEqual(self.put(content="two", now=T3), "revived")
        record = self.record()
        self.assertIsNone(record["deleted_at"])
        self.assertEqual(record["content"], "two")
        self.assertEqual(record["current_version"], 2)
        rows = records.versions(self.conn, self.record_id)
        self.assertEqual([row["content"] for row in rows], ["one", "two"])

    def test_a_revived_record_is_the_same_record(self) -> None:
        self.put(content="one", now=T3)
        self.assertEqual(self.record()["id"], self.record_id)
        self.assertEqual(self.count("records"), 1)

    def test_a_revived_record_has_seen_at_and_updated_at_moved_to_now(self) -> None:
        self.put(content="one", now=T3)
        record = self.record()
        self.assertEqual(record["seen_at"], T3)
        self.assertEqual(record["updated_at"], T3)
        self.assertEqual(record["created_at"], T1)

    def test_a_record_revived_with_new_content_has_updated_at_moved_to_now(self) -> None:
        self.put(content="two", now=T4)
        record = self.record()
        self.assertEqual(record["seen_at"], T4)
        self.assertEqual(record["updated_at"], T4)


class VersionSnapshotTests(StoreTestCase):
    def assert_version_equals_record(self, version_number: int) -> None:
        record = self.record()
        version = records.versions(self.conn, record["id"])[version_number - 1]
        self.assertEqual(version["version"], version_number)
        for column in ("content", "content_hash", "size_bytes", "frontmatter", "title"):
            with self.subTest(column=column):
                self.assertEqual(version[column], record[column])

    def test_the_version_of_an_insert_equals_the_record(self) -> None:
        self.put(content="one", now=T1, title="First", frontmatter={"n": 1})
        self.assert_version_equals_record(1)

    def test_the_version_of_an_update_equals_the_record(self) -> None:
        self.put(content="one", now=T1, title="First", frontmatter={"n": 1})
        self.put(content="two two", now=T2, title="Second", frontmatter={"n": 2})
        self.assert_version_equals_record(2)

    def test_the_version_of_a_revive_with_new_content_equals_the_record(self) -> None:
        self.put(content="one", now=T1, title="First", frontmatter={"n": 1})
        records.tombstone(self.conn, self.record()["id"], T2)
        self.put(content="three", now=T3, title="Third", frontmatter={"n": 3})
        self.assert_version_equals_record(2)

    def test_a_later_title_change_leaves_the_version_as_it_was_written(self) -> None:
        self.put(content="one", now=T1, title="First", frontmatter={"n": 1})
        self.put(content="one", now=T2, title="Second", frontmatter={"n": 2})
        version = records.versions(self.conn, self.record()["id"])[0]
        self.assertEqual(version["title"], "First")
        self.assertEqual(version["frontmatter"], {"n": 1})


class ReturnValueTests(StoreTestCase):
    def test_every_call_returns_one_of_the_four_words(self) -> None:
        returned = [self.put(content="one", now=T1), self.put(content="one", now=T2)]
        returned.append(self.put(content="two", now=T3))
        records.tombstone(self.conn, self.record()["id"], T3)
        returned.append(self.put(content="two", now=T4))
        self.assertEqual(returned, ["inserted", "unchanged", "updated", "revived"])
        self.assertEqual(
            returned, [records.INSERTED, records.UNCHANGED, records.UPDATED, records.REVIVED]
        )


class ClockTests(StoreTestCase):
    def test_with_no_now_the_time_is_the_package_clocks(self) -> None:
        with mock.patch("apt_local.clock.utc_now", return_value=T3):
            self.put(now=None)
        record = self.record()
        self.assertEqual(record["created_at"], T3)
        self.assertEqual(record["seen_at"], T3)
        self.assertEqual(record["updated_at"], T3)
        self.assertEqual(records.versions(self.conn, record["id"])[0]["created_at"], T3)

    def test_a_now_that_is_given_is_used_and_the_clock_is_not_read(self) -> None:
        with mock.patch("apt_local.clock.utc_now", side_effect=AssertionError("clock read")):
            self.put(now=T2)
        self.assertEqual(self.record()["created_at"], T2)


if __name__ == "__main__":
    unittest.main()
