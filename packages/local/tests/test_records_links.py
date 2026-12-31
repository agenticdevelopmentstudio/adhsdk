"""Links from a derived record to the raw records it rests on (apt_local.records)."""
from __future__ import annotations

import unittest
from typing import List, Tuple

from apt_local import records

from support import T1, T2, T3, T4, StoreTestCase

CHANGED = "a record it rests on changed"
REMOVED = "a record it rests on was removed"


class LinkTestCase(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put("raw.md", "raw text", now=T1)
        self.put("derived.md", "derived text", now=T1, layer="derived")
        self.raw_id = self.record("raw.md")["id"]
        self.derived_id = self.record("derived.md")["id"]

    def links(self) -> List[Tuple[str, str, str]]:
        rows = self.conn.execute(
            "SELECT derived_id, raw_id, raw_hash FROM record_links ORDER BY derived_id, raw_id"
        )
        return [tuple(row) for row in rows]


class LinkTests(LinkTestCase):
    def test_link_stores_the_raw_records_current_content_hash(self) -> None:
        records.link(self.conn, self.derived_id, self.raw_id)
        raw_hash = self.record("raw.md")["content_hash"]
        self.assertEqual(self.links(), [(self.derived_id, self.raw_id, raw_hash)])

    def test_link_again_for_the_same_pair_replaces_the_row(self) -> None:
        records.link(self.conn, self.derived_id, self.raw_id)
        first_hash = self.links()[0][2]
        self.put("raw.md", "raw text, changed", now=T2)
        records.link(self.conn, self.derived_id, self.raw_id)
        new_hash = self.record("raw.md")["content_hash"]
        self.assertNotEqual(new_hash, first_hash)
        self.assertEqual(self.links(), [(self.derived_id, self.raw_id, new_hash)])

    def test_link_to_a_raw_id_with_no_record_stores_an_empty_hash(self) -> None:
        records.link(self.conn, self.derived_id, "no-such-id")
        self.assertEqual(self.links(), [(self.derived_id, "no-such-id", "")])

    def test_a_derived_record_can_be_linked_to_several_raw_records(self) -> None:
        self.put("raw2.md", "second raw", now=T1)
        records.link(self.conn, self.derived_id, self.raw_id)
        records.link(self.conn, self.derived_id, self.record("raw2.md")["id"])
        self.assertEqual(len(self.links()), 2)

    def test_link_returns_nothing(self) -> None:
        self.assertIsNone(records.link(self.conn, self.derived_id, self.raw_id))


class LinkReasonTests(LinkTestCase):
    def setUp(self) -> None:
        super().setUp()
        records.link(self.conn, self.derived_id, self.raw_id)

    def test_the_reason_is_empty_while_the_raw_record_is_live_and_unchanged(self) -> None:
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_the_reason_is_empty_after_the_raw_record_is_only_seen_again(self) -> None:
        self.assertEqual(self.put("raw.md", "raw text", now=T2), "unchanged")
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_the_reason_is_changed_after_the_raw_content_changes(self) -> None:
        self.assertEqual(self.put("raw.md", "raw text, changed", now=T2), "updated")
        self.assertEqual(records.link_reason(self.conn, self.derived_id), CHANGED)
        self.assertEqual(records.REASON_CHANGED, CHANGED)

    def test_the_reason_is_removed_when_the_raw_record_is_tombstoned(self) -> None:
        records.tombstone(self.conn, self.raw_id, T2)
        self.assertEqual(records.link_reason(self.conn, self.derived_id), REMOVED)
        self.assertEqual(records.REASON_REMOVED, REMOVED)

    def test_the_reason_is_removed_when_the_raw_record_is_missing(self) -> None:
        self.conn.execute("DELETE FROM records WHERE id = ?", (self.raw_id,))
        self.assertEqual(records.link_reason(self.conn, self.derived_id), REMOVED)

    def test_the_reason_is_removed_for_a_link_to_an_id_that_never_had_a_record(self) -> None:
        self.put("other.md", "other derived", now=T1)
        other_id = self.record("other.md")["id"]
        records.link(self.conn, other_id, "no-such-id")
        self.assertEqual(records.link_reason(self.conn, other_id), REMOVED)

    def test_the_reason_is_empty_for_a_record_with_no_link(self) -> None:
        self.assertEqual(records.link_reason(self.conn, self.raw_id), "")
        self.assertEqual(records.link_reason(self.conn, "no-such-id"), "")

    def test_the_reason_is_empty_again_after_the_raw_record_is_revived_unchanged(self) -> None:
        records.tombstone(self.conn, self.raw_id, T2)
        records.revive(self.conn, self.raw_id, T3)
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_the_reason_is_empty_again_after_an_upsert_revives_the_linked_content(self) -> None:
        records.tombstone(self.conn, self.raw_id, T2)
        self.assertEqual(self.put("raw.md", "raw text", now=T3), "revived")
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_the_reason_is_empty_again_after_the_derived_record_is_linked_anew(self) -> None:
        self.put("raw.md", "raw text, changed", now=T2)
        records.link(self.conn, self.derived_id, self.raw_id)
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_a_title_only_change_to_the_raw_record_leaves_the_reason_empty(self) -> None:
        self.assertEqual(self.put("raw.md", "raw text", now=T2, title="New title"), "unchanged")
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_a_raw_record_that_appears_after_the_link_reads_as_changed(self) -> None:
        self.put("later-derived.md", "later derived", now=T1)
        derived_id = self.record("later-derived.md")["id"]
        records.link(self.conn, derived_id, "late-raw")
        self.assertEqual(records.link_reason(self.conn, derived_id), REMOVED)
        self.conn.execute(
            "INSERT INTO records (id, project_id, kind, ref, source_key, content, content_hash,"
            " seen_at, created_at, updated_at) VALUES ('late-raw', 'p1', 'doc', 'late.md',"
            " 'p1:doc:late.md', 'late', 'late-hash', ?, ?, ?)",
            (T4, T4, T4),
        )
        self.assertEqual(records.link_reason(self.conn, derived_id), CHANGED)


class SeveralLinksTests(LinkTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put("raw2.md", "second raw", now=T1)
        self.put("raw3.md", "third raw", now=T1)
        self.raw2_id = self.record("raw2.md")["id"]
        self.raw3_id = self.record("raw3.md")["id"]
        for raw_id in (self.raw_id, self.raw2_id, self.raw3_id):
            records.link(self.conn, self.derived_id, raw_id)

    def test_the_reason_is_empty_while_every_linked_record_is_live_and_unchanged(self) -> None:
        self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_one_changed_record_among_several_gives_changed(self) -> None:
        self.put("raw2.md", "second raw, changed", now=T2)
        self.assertEqual(records.link_reason(self.conn, self.derived_id), CHANGED)

    def test_one_removed_record_among_several_gives_removed(self) -> None:
        records.tombstone(self.conn, self.raw3_id, T2)
        self.assertEqual(records.link_reason(self.conn, self.derived_id), REMOVED)

    def test_a_removed_record_is_reported_before_a_changed_one(self) -> None:
        self.conn.commit()
        for changed, removed in ((self.raw_id, self.raw3_id), (self.raw3_id, self.raw_id)):
            with self.subTest(changed=changed):
                self.conn.execute(
                    "UPDATE records SET content_hash = 'another' WHERE id = ?", (changed,)
                )
                records.tombstone(self.conn, removed, T2)
                self.assertEqual(records.link_reason(self.conn, self.derived_id), REMOVED)
                self.conn.rollback()
                self.assertEqual(records.link_reason(self.conn, self.derived_id), "")

    def test_another_derived_records_links_are_not_read(self) -> None:
        self.put("other.md", "other derived", now=T1)
        other_id = self.record("other.md")["id"]
        records.link(self.conn, other_id, self.raw2_id)
        records.tombstone(self.conn, self.raw_id, T2)
        self.assertEqual(records.link_reason(self.conn, other_id), "")
        self.assertEqual(records.link_reason(self.conn, self.derived_id), REMOVED)


if __name__ == "__main__":
    unittest.main()
