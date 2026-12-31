"""The store's functions on a database that held narratives' tables (apt_local.records)."""
from __future__ import annotations

import unittest
from typing import Any, Dict, List

from apt_local import records

import legacy_fixture as fixture
from support import T1, T2, T3, AdoptedTestCase, all_rows, foreign_key_violations

PLAN = {"project_id": fixture.PROJECT_ID, "kind": "doc", "ref": "notes/plan.md"}
REMOVED = {"project_id": fixture.PROJECT_ID, "kind": "doc", "ref": "notes/removed.md"}
NO_VERSION = {"project_id": fixture.PROJECT_ID, "kind": "doc", "ref": "notes/no-version.md"}


class AdoptedStoreTestCase(AdoptedTestCase):
    def record(self, record_id: str) -> Dict[str, Any]:
        """The record with the id, live or tombstoned, as ``records.get`` returns it."""
        found = [
            row for row in records.get(self.conn, include_deleted=True) if row["id"] == record_id
        ]
        self.assertEqual(len(found), 1, record_id)
        return found[0]

    def version_numbers(self, record_id: str) -> List[int]:
        return [row["version"] for row in records.versions(self.conn, record_id)]

    def count(self, table: str) -> int:
        return len(all_rows(self.conn, table))


class UpsertSameContentTests(AdoptedStoreTestCase):
    def test_the_same_content_for_an_existing_record_is_unchanged(self) -> None:
        result = records.upsert(self.conn, content=fixture.LIVE_CONTENT, now=T1, **PLAN)
        self.assertEqual(result, records.UNCHANGED)

    def test_it_adds_no_version_and_leaves_current_version_as_it_was(self) -> None:
        records.upsert(self.conn, content=fixture.LIVE_CONTENT, now=T1, **PLAN)
        self.assertEqual(self.version_numbers(fixture.LIVE_ID), [1, 2])
        self.assertEqual(self.record(fixture.LIVE_ID)["current_version"], 2)
        self.assertEqual(self.count("record_versions"), len(fixture.LEGACY_VERSIONS))

    def test_it_adds_no_record_and_marks_the_one_it_found_seen(self) -> None:
        records.upsert(self.conn, content=fixture.LIVE_CONTENT, now=T1, **PLAN)
        self.assertEqual(self.count("records"), len(fixture.LEGACY_RECORDS))
        record = self.record(fixture.LIVE_ID)
        self.assertEqual(record["seen_at"], T1)
        self.assertEqual(record["updated_at"], fixture.G2)
        self.assertEqual(record["created_at"], fixture.G1)

    def test_a_record_of_no_project_is_found_by_a_project_of_none(self) -> None:
        result = records.upsert(
            self.conn,
            project_id=None,
            kind="memory",
            ref="notes/caf\u00e9.md",
            content=fixture.CRLF_CONTENT,
            now=T1,
        )
        self.assertEqual(result, records.UNCHANGED)

    def test_a_record_with_no_version_row_and_the_same_content_is_unchanged(self) -> None:
        result = records.upsert(
            self.conn, content=fixture.NO_VERSION_CONTENT, now=T1, **NO_VERSION
        )
        self.assertEqual(result, records.UNCHANGED)
        self.assertEqual(self.version_numbers(fixture.NO_VERSION_ID), [])


class UpsertSameContentWithForeignKeysOnTests(UpsertSameContentTests):
    FOREIGN_KEYS = True


class UpsertDifferentContentTests(AdoptedStoreTestCase):
    def test_different_content_for_an_existing_record_is_updated(self) -> None:
        result = records.upsert(self.conn, content="# Plan\n\nthird draft\n", now=T1, **PLAN)
        self.assertEqual(result, records.UPDATED)

    def test_it_adds_a_version_numbered_one_above_the_records_highest(self) -> None:
        records.upsert(self.conn, content="# Plan\n\nthird draft\n", now=T1, **PLAN)
        self.assertEqual(self.version_numbers(fixture.LIVE_ID), [1, 2, 3])
        self.assertEqual(self.record(fixture.LIVE_ID)["current_version"], 3)
        newest = records.versions(self.conn, fixture.LIVE_ID)[-1]
        self.assertEqual(newest["content"], "# Plan\n\nthird draft\n")
        self.assertEqual(newest["document_id"], fixture.LIVE_ID)
        self.assertEqual(newest["created_at"], T1)

    def test_the_adopted_versions_are_left_as_they_were(self) -> None:
        before = records.versions(self.conn, fixture.LIVE_ID)
        records.upsert(self.conn, content="# Plan\n\nthird draft\n", now=T1, **PLAN)
        self.assertEqual(records.versions(self.conn, fixture.LIVE_ID)[:2], before)

    def test_the_new_version_has_an_id_no_adopted_version_has(self) -> None:
        adopted = {row["id"] for row in all_rows(self.conn, "record_versions")}
        records.upsert(self.conn, content="# Plan\n\nthird draft\n", now=T1, **PLAN)
        newest = records.versions(self.conn, fixture.LIVE_ID)[-1]
        self.assertEqual(len(newest["id"]), 36)
        self.assertNotIn(newest["id"], adopted)

    def test_a_second_change_is_numbered_one_above_the_first(self) -> None:
        records.upsert(self.conn, content="third", now=T1, **PLAN)
        records.upsert(self.conn, content="fourth", now=T2, **PLAN)
        self.assertEqual(self.version_numbers(fixture.LIVE_ID), [1, 2, 3, 4])
        self.assertEqual(self.record(fixture.LIVE_ID)["current_version"], 4)

    def test_a_record_that_had_no_version_row_gets_version_1(self) -> None:
        result = records.upsert(self.conn, content="written at last", now=T1, **NO_VERSION)
        self.assertEqual(result, records.UPDATED)
        self.assertEqual(self.version_numbers(fixture.NO_VERSION_ID), [1])
        self.assertEqual(self.record(fixture.NO_VERSION_ID)["current_version"], 1)

    def test_the_record_keeps_its_id_its_source_key_and_its_created_at(self) -> None:
        before = self.record(fixture.LIVE_ID)
        records.upsert(self.conn, content="third", now=T1, scope="another-scope", **PLAN)
        after = self.record(fixture.LIVE_ID)
        self.assertEqual(after["id"], fixture.LIVE_ID)
        self.assertEqual(after["source_key"], before["source_key"])
        self.assertEqual(after["created_at"], fixture.G1)
        self.assertEqual(after["updated_at"], T1)


class UpsertDifferentContentWithForeignKeysOnTests(UpsertDifferentContentTests):
    FOREIGN_KEYS = True


class UpsertOtherRecordsTests(AdoptedStoreTestCase):
    def test_the_tombstoned_records_ref_with_the_same_content_is_revived(self) -> None:
        result = records.upsert(self.conn, content=fixture.TOMBSTONED_CONTENT, now=T1, **REMOVED)
        self.assertEqual(result, records.REVIVED)
        self.assertIsNone(self.record(fixture.TOMBSTONED_ID)["deleted_at"])
        self.assertEqual(self.version_numbers(fixture.TOMBSTONED_ID), [1])
        self.assertEqual(self.count("records"), len(fixture.LEGACY_RECORDS))

    def test_the_tombstoned_records_ref_with_different_content_is_revived_with_a_version(
        self,
    ) -> None:
        result = records.upsert(self.conn, content="back, and changed", now=T1, **REMOVED)
        self.assertEqual(result, records.REVIVED)
        self.assertEqual(self.version_numbers(fixture.TOMBSTONED_ID), [1, 2])

    def test_a_new_ref_is_inserted_beside_the_adopted_records(self) -> None:
        result = records.upsert(
            self.conn, project_id=fixture.PROJECT_ID, kind="doc", ref="notes/new.md",
            content="new", now=T1,
        )
        self.assertEqual(result, records.INSERTED)
        self.assertEqual(self.count("records"), len(fixture.LEGACY_RECORDS) + 1)
        self.assertEqual(self.count("record_versions"), len(fixture.LEGACY_VERSIONS) + 1)


class ReadsTests(AdoptedStoreTestCase):
    def test_get_returns_the_live_adopted_records_and_leaves_out_the_tombstoned_one(self) -> None:
        ids = {row["id"] for row in records.get(self.conn)}
        self.assertEqual(len(ids), len(fixture.LEGACY_RECORDS) - 1)
        self.assertNotIn(fixture.TOMBSTONED_ID, ids)
        every = {row["id"] for row in records.get(self.conn, include_deleted=True)}
        self.assertIn(fixture.TOMBSTONED_ID, every)

    def test_get_reads_the_old_meta_json_as_the_frontmatter_dict(self) -> None:
        self.assertEqual(
            self.record(fixture.META_ID)["frontmatter"],
            {"author": "Ada", "files": ["parser.py", "tests/test_parser.py"], "redactions": 2},
        )
        self.assertEqual(self.record(fixture.LIVE_ID)["frontmatter"], {})

    def test_get_reads_a_live_adopted_records_deleted_at_as_none(self) -> None:
        self.assertIsNone(self.record(fixture.LIVE_ID)["deleted_at"])
        self.assertEqual(self.record(fixture.TOMBSTONED_ID)["deleted_at"], fixture.TOMBSTONED_AT)

    def test_get_by_project_and_kind_finds_the_adopted_records(self) -> None:
        refs = [row["ref"] for row in records.get(self.conn, fixture.PROJECT_ID, "doc")]
        self.assertEqual(refs, ["notes/no-version.md", "notes/plan.md"])
        self.assertEqual([row["id"] for row in records.get(self.conn, "")], [fixture.CRLF_ID])

    def test_versions_returns_the_adopted_versions_in_order(self) -> None:
        found = records.versions(self.conn, fixture.LIVE_ID)
        self.assertEqual([row["version"] for row in found], [1, 2])
        self.assertEqual(
            [row["content"] for row in found], [fixture.LIVE_FIRST_CONTENT, fixture.LIVE_CONTENT]
        )
        self.assertEqual(found[0]["frontmatter"], {"note": "as gathered"})
        self.assertEqual(found[1]["frontmatter"], {})

    def test_live_refs_returns_the_refs_of_the_live_adopted_records(self) -> None:
        self.assertEqual(
            records.live_refs(self.conn, fixture.PROJECT_ID, "doc"),
            {"notes/plan.md", "notes/no-version.md"},
        )

    def test_counts_reports_live_tombstoned_and_bytes_per_project_and_kind(self) -> None:
        docs = [row for row in fixture.LEGACY_RECORDS if row["kind"] == "doc"]
        self.assertEqual(
            records.counts(self.conn),
            [
                {
                    "project_id": "",
                    "kind": "memory",
                    "live": 1,
                    "deleted": 0,
                    "bytes": len(fixture.CRLF_CONTENT.encode("utf-8")),
                },
                {
                    "project_id": fixture.PROJECT_ID,
                    "kind": "commit",
                    "live": 1,
                    "deleted": 0,
                    "bytes": len(fixture.META_CONTENT),
                },
                {
                    "project_id": fixture.PROJECT_ID,
                    "kind": "doc",
                    "live": 2,
                    "deleted": 1,
                    "bytes": sum(row["size_bytes"] for row in docs),
                },
                {
                    "project_id": fixture.PROJECT_ID,
                    "kind": "summary",
                    "live": 1,
                    "deleted": 0,
                    "bytes": len(fixture.DERIVED_CONTENT),
                },
            ],
        )


class TombstoneTests(AdoptedStoreTestCase):
    def test_tombstone_marks_a_live_adopted_record_and_keeps_its_versions(self) -> None:
        self.assertEqual(records.tombstone(self.conn, fixture.LIVE_ID, T1), 1)
        self.assertEqual(self.record(fixture.LIVE_ID)["deleted_at"], T1)
        self.assertEqual(self.version_numbers(fixture.LIVE_ID), [1, 2])

    def test_tombstone_leaves_the_adopted_tombstone_with_its_first_time(self) -> None:
        self.assertEqual(records.tombstone(self.conn, fixture.TOMBSTONED_ID, T1), 0)
        self.assertEqual(self.record(fixture.TOMBSTONED_ID)["deleted_at"], fixture.TOMBSTONED_AT)

    def test_revive_clears_the_adopted_tombstone(self) -> None:
        self.assertEqual(records.revive(self.conn, fixture.TOMBSTONED_ID, T1), 1)
        record = self.record(fixture.TOMBSTONED_ID)
        self.assertIsNone(record["deleted_at"])
        self.assertEqual(record["updated_at"], T1)

    def test_revive_does_nothing_to_a_record_whose_deleted_at_was_an_empty_string(self) -> None:
        self.assertEqual(records.revive(self.conn, fixture.LIVE_ID, T1), 0)

    def test_tombstone_missing_marks_the_adopted_records_not_seen(self) -> None:
        marked = records.tombstone_missing(
            self.conn, fixture.PROJECT_ID, "doc", ["notes/plan.md"], T1
        )
        self.assertEqual(marked, 1)
        self.assertEqual(self.record(fixture.NO_VERSION_ID)["deleted_at"], T1)
        self.assertIsNone(self.record(fixture.LIVE_ID)["deleted_at"])
        self.assertEqual(self.record(fixture.TOMBSTONED_ID)["deleted_at"], fixture.TOMBSTONED_AT)


class LinkTests(AdoptedStoreTestCase):
    def test_the_adopted_link_reads_as_changed_since_it_rests_on_the_first_content(self) -> None:
        self.assertEqual(records.link_reason(self.conn, fixture.DERIVED_ID), records.REASON_CHANGED)

    def test_linking_again_takes_the_raw_records_current_hash(self) -> None:
        records.link(self.conn, fixture.DERIVED_ID, fixture.LIVE_ID)
        self.assertEqual(records.link_reason(self.conn, fixture.DERIVED_ID), "")
        links = all_rows(self.conn, "record_links")
        self.assertEqual(len(links), 1)
        self.assertEqual(links[0]["raw_hash"], fixture.content_hash(fixture.LIVE_CONTENT))

    def test_a_link_to_the_adopted_tombstone_reads_as_removed(self) -> None:
        records.link(self.conn, fixture.DERIVED_ID, fixture.TOMBSTONED_ID)
        self.assertEqual(records.link_reason(self.conn, fixture.DERIVED_ID), records.REASON_REMOVED)


class TransactionTests(AdoptedStoreTestCase):
    def test_a_write_after_the_change_leaves_the_transaction_to_the_caller(self) -> None:
        self.assertFalse(self.conn.in_transaction)
        records.upsert(self.conn, content="third", now=T3, **PLAN)
        self.assertTrue(self.conn.in_transaction)

    def test_a_rollback_undoes_the_write_and_not_the_change(self) -> None:
        records.upsert(self.conn, content="third", now=T3, **PLAN)
        records.tombstone(self.conn, fixture.META_ID, T3)
        self.conn.rollback()
        self.assertEqual(self.version_numbers(fixture.LIVE_ID), [1, 2])
        self.assertEqual(self.record(fixture.LIVE_ID)["content"], fixture.LIVE_CONTENT)
        self.assertIsNone(self.record(fixture.META_ID)["deleted_at"])
        self.assertEqual(self.count("records"), len(fixture.LEGACY_RECORDS))

    def test_a_committed_write_is_seen_by_another_connection(self) -> None:
        records.upsert(self.conn, content="third", now=T3, **PLAN)
        self.conn.commit()
        other = self.connect()
        self.assertEqual([row["version"] for row in records.versions(other, fixture.LIVE_ID)], [1, 2, 3])


class WritesWithForeignKeysOnTests(AdoptedStoreTestCase):
    FOREIGN_KEYS = True

    def test_writes_to_a_referenced_record_keep_every_reference_resolving(self) -> None:
        records.upsert(self.conn, content="third", now=T1, **PLAN)
        records.tombstone(self.conn, fixture.LIVE_ID, T2)
        records.revive(self.conn, fixture.LIVE_ID, T3)
        self.conn.commit()
        self.assertEqual(foreign_key_violations(self.conn), [])
        self.assertEqual(len(all_rows(self.conn, fixture.REFERENCING_TABLE)), 1)


if __name__ == "__main__":
    unittest.main()
