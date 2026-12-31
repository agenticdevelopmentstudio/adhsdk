"""No write of the record store ends the caller's transaction (apt_local.records)."""
from __future__ import annotations

import unittest

from apt_local import records
from apt_local.migrations import LEDGER_TABLE, MARKS_TABLE

from support import T1, T2, T3, StoreTestCase, table_names


class WritesLeaveTheTransactionOpenTests(StoreTestCase):
    def test_after_upsert_the_connection_is_in_a_transaction(self) -> None:
        self.assertFalse(self.conn.in_transaction)
        self.put(now=T1)
        self.assertTrue(self.conn.in_transaction)

    def test_a_rollback_after_upsert_removes_the_record_and_its_version(self) -> None:
        self.put(now=T1)
        self.assertEqual(self.count("records"), 1)
        self.assertEqual(self.count("record_versions"), 1)
        self.conn.rollback()
        self.assertEqual(self.count("records"), 0)
        self.assertEqual(self.count("record_versions"), 0)

    def test_an_upsert_that_is_never_committed_is_not_seen_by_another_connection(self) -> None:
        self.put(now=T1)
        other = self.open(self.path)
        self.assertEqual(records.get(other, include_deleted=True), [])

    def test_a_rollback_after_an_update_removes_only_the_new_version(self) -> None:
        self.put(content="one", now=T1)
        self.conn.commit()
        self.put(content="two", now=T2)
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        record = self.record()
        self.assertEqual(record["content"], "one")
        self.assertEqual(record["current_version"], 1)
        self.assertEqual(
            [row["content"] for row in records.versions(self.conn, record["id"])], ["one"]
        )

    def test_a_rollback_after_an_unchanged_upsert_puts_seen_at_back(self) -> None:
        self.put(content="one", now=T1)
        self.conn.commit()
        self.put(content="one", now=T2)
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        self.assertEqual(self.record()["seen_at"], T1)

    def test_a_rollback_after_tombstone_leaves_the_record_live(self) -> None:
        self.put(now=T1)
        self.conn.commit()
        records.tombstone(self.conn, self.record()["id"], T2)
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        record = self.record()
        self.assertIsNone(record["deleted_at"])
        self.assertEqual(record["updated_at"], T1)

    def test_a_rollback_after_revive_leaves_the_record_tombstoned(self) -> None:
        self.put(now=T1)
        records.tombstone(self.conn, self.record()["id"], T2)
        self.conn.commit()
        self.assertEqual(records.revive(self.conn, self.record()["id"], T3), 1)
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        self.assertEqual(self.record()["deleted_at"], T2)

    def test_a_rollback_after_tombstone_missing_leaves_the_records_live(self) -> None:
        self.put("a.md", now=T1)
        self.put("b.md", now=T1)
        self.conn.commit()
        self.assertEqual(records.tombstone_missing(self.conn, "p1", "doc", [], T2), 2)
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        self.assertEqual(records.live_refs(self.conn, "p1", "doc"), {"a.md", "b.md"})

    def test_a_rollback_after_link_removes_the_link(self) -> None:
        self.put("raw.md", now=T1)
        self.put("derived.md", now=T1)
        self.conn.commit()
        records.link(self.conn, self.record("derived.md")["id"], self.record("raw.md")["id"])
        self.assertTrue(self.conn.in_transaction)
        self.assertEqual(self.count("record_links"), 1)
        self.conn.rollback()
        self.assertEqual(self.count("record_links"), 0)

    def test_a_rollback_undoes_only_what_came_after_the_callers_commit(self) -> None:
        self.put("kept.md", now=T1)
        self.conn.commit()
        self.put("dropped.md", now=T2)
        self.conn.rollback()
        self.assertEqual([row["ref"] for row in records.get(self.conn)], ["kept.md"])

    def test_several_writes_are_one_transaction_the_caller_ends(self) -> None:
        self.put("a.md", now=T1)
        self.put("b.md", now=T1)
        records.tombstone(self.conn, self.record("a.md")["id"], T2)
        records.link(self.conn, self.record("b.md")["id"], self.record("a.md")["id"])
        self.assertTrue(self.conn.in_transaction)
        self.conn.rollback()
        self.assertEqual(self.count("records"), 0)
        self.assertEqual(self.count("record_versions"), 0)
        self.assertEqual(self.count("record_links"), 0)

    def test_a_rollback_after_the_store_is_opened_keeps_its_tables(self) -> None:
        self.conn.rollback()
        self.assertEqual(
            table_names(self.conn),
            sorted([LEDGER_TABLE, MARKS_TABLE, "record_links", "record_versions", "records"]),
        )


class ReadsOpenNoTransactionTests(StoreTestCase):
    def test_the_read_functions_leave_the_connection_out_of_a_transaction(self) -> None:
        self.put(now=T1)
        self.conn.commit()
        record_id = self.record()["id"]
        records.get(self.conn)
        records.versions(self.conn, record_id)
        records.live_refs(self.conn, "p1", "doc")
        records.link_reason(self.conn, record_id)
        records.counts(self.conn)
        self.assertFalse(self.conn.in_transaction)


if __name__ == "__main__":
    unittest.main()
