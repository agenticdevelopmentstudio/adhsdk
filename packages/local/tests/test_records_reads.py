"""Reading records, versions, refs and counts (apt_local.records)."""
from __future__ import annotations

import unittest
from typing import List, Tuple

from apt_local import records

from support import RECORDS_COLUMNS, T1, T2, T3, VERSIONS_COLUMNS, StoreTestCase


class ReadTestCase(StoreTestCase):
    """Project p1 has docs b.md, a.md and gone.md (tombstoned) and a memory;
    project p2 has one doc; one memory belongs to no project."""

    def setUp(self) -> None:
        super().setUp()
        self.put("b.md", "bb", now=T1)
        self.put("a.md", "a", now=T1)
        self.put("gone.md", "gone!", now=T1)
        self.put("m.md", "mem", kind="memory", now=T1)
        self.put("a.md", "p2 text", project_id="p2", now=T1)
        self.put("g.md", "global", project_id="", kind="memory", now=T1)
        records.tombstone(self.conn, self.record("gone.md")["id"], T2)

    def keys(self, rows: List[dict]) -> List[Tuple[str, str, str]]:
        return [(row["project_id"], row["kind"], row["ref"]) for row in rows]


class GetTests(ReadTestCase):
    def test_get_hides_tombstoned_records_unless_asked(self) -> None:
        refs = [row["ref"] for row in records.get(self.conn, "p1", "doc")]
        self.assertEqual(refs, ["a.md", "b.md"])

    def test_get_includes_tombstoned_records_when_asked(self) -> None:
        refs = [row["ref"] for row in records.get(self.conn, "p1", "doc", include_deleted=True)]
        self.assertEqual(refs, ["a.md", "b.md", "gone.md"])

    def test_get_filters_by_project(self) -> None:
        self.assertEqual(self.keys(records.get(self.conn, "p2")), [("p2", "doc", "a.md")])

    def test_get_filters_by_kind_when_given(self) -> None:
        self.assertEqual(
            self.keys(records.get(self.conn, "p1", "memory")), [("p1", "memory", "m.md")]
        )
        self.assertEqual(
            sorted(self.keys(records.get(self.conn, kind="memory"))),
            [("", "memory", "g.md"), ("p1", "memory", "m.md")],
        )

    def test_get_returns_every_kind_of_the_project_when_no_kind_is_given(self) -> None:
        self.assertEqual(
            self.keys(records.get(self.conn, "p1")),
            [("p1", "doc", "a.md"), ("p1", "doc", "b.md"), ("p1", "memory", "m.md")],
        )

    def test_get_orders_by_kind_then_ref(self) -> None:
        self.put("0.md", "zero", kind="zebra", now=T1)
        self.put("z.md", "last doc", now=T1)
        got = [(row["kind"], row["ref"]) for row in records.get(self.conn, "p1")]
        self.assertEqual(
            got,
            [("doc", "a.md"), ("doc", "b.md"), ("doc", "z.md"), ("memory", "m.md"),
             ("zebra", "0.md")],
        )

    def test_get_with_no_project_returns_every_projects_records(self) -> None:
        self.assertEqual(
            sorted(self.keys(records.get(self.conn))),
            [("", "memory", "g.md"), ("p1", "doc", "a.md"), ("p1", "doc", "b.md"),
             ("p1", "memory", "m.md"), ("p2", "doc", "a.md")],
        )

    def test_get_with_the_empty_project_returns_the_records_of_no_project(self) -> None:
        self.assertEqual(self.keys(records.get(self.conn, "")), [("", "memory", "g.md")])

    def test_get_returns_an_empty_list_for_an_unknown_project(self) -> None:
        self.assertEqual(records.get(self.conn, "no-such-project"), [])
        self.assertEqual(records.get(self.conn, "p1", "no-such-kind"), [])

    def test_a_row_has_frontmatter_as_a_dict(self) -> None:
        self.put("fm.md", "text", frontmatter={"tags": ["x", "y"], "n": 1}, now=T1)
        row = self.record("fm.md")
        self.assertIsInstance(row["frontmatter"], dict)
        self.assertEqual(row["frontmatter"], {"tags": ["x", "y"], "n": 1})
        self.assertEqual(self.record("a.md")["frontmatter"], {})

    def test_a_live_rows_deleted_at_is_none(self) -> None:
        row = records.get(self.conn, "p1", "doc")[0]
        self.assertIn("deleted_at", row)
        self.assertIsNone(row["deleted_at"])

    def test_a_tombstoned_rows_deleted_at_is_the_time_it_was_tombstoned(self) -> None:
        self.assertEqual(self.record("gone.md")["deleted_at"], T2)

    def test_a_row_is_a_dict_with_every_column_of_the_table(self) -> None:
        row = records.get(self.conn, "p1", "doc")[0]
        self.assertIsInstance(row, dict)
        self.assertEqual(list(row), RECORDS_COLUMNS)
        self.assertEqual(row["ref"], "a.md")
        self.assertEqual(row["content"], "a")

    def test_nested_and_non_ascii_frontmatter_round_trips(self) -> None:
        frontmatter = {
            "título": "né 日本 \U0001F600",
            "nested": {"list": [1, 2.5, None, True, {"deep": "ß"}], "empty": {}},
            "quote": 'he said "hi"\n',
        }
        self.put("fm.md", "text", frontmatter=frontmatter, now=T1)
        self.conn.commit()
        other = self.open(self.path)
        row = [r for r in records.get(other, "p1", "doc") if r["ref"] == "fm.md"][0]
        self.assertEqual(row["frontmatter"], frontmatter)

    def test_empty_frontmatter_text_in_the_database_reads_as_an_empty_dict(self) -> None:
        self.conn.execute("UPDATE records SET frontmatter = '' WHERE ref = 'a.md'")
        self.assertEqual(self.record("a.md")["frontmatter"], {})


class VersionsTests(StoreTestCase):
    def test_versions_are_returned_in_version_order(self) -> None:
        self.put(content="one", now=T1)
        self.put(content="two", now=T2)
        self.put(content="three", now=T3)
        record_id = self.record()["id"]
        # Rows are read back lowest first, whatever order the table holds them in.
        self.conn.execute(
            "UPDATE record_versions SET version = version + 10 WHERE document_id = ?"
            " AND version = 1",
            (record_id,),
        )
        rows = records.versions(self.conn, record_id)
        self.assertEqual([row["version"] for row in rows], [2, 3, 11])
        self.assertEqual([row["content"] for row in rows], ["two", "three", "one"])

    def test_a_version_row_has_frontmatter_as_a_dict(self) -> None:
        self.put(content="one", now=T1, frontmatter={"n": 1})
        self.put(content="two", now=T2)
        rows = records.versions(self.conn, self.record()["id"])
        self.assertEqual([row["frontmatter"] for row in rows], [{"n": 1}, {}])
        self.assertIsInstance(rows[0]["frontmatter"], dict)

    def test_a_version_row_is_a_dict_with_every_column_of_the_table(self) -> None:
        self.put(content="one", now=T1)
        row = records.versions(self.conn, self.record()["id"])[0]
        self.assertIsInstance(row, dict)
        self.assertEqual(list(row), VERSIONS_COLUMNS)

    def test_versions_of_an_unknown_record_is_an_empty_list(self) -> None:
        self.assertEqual(records.versions(self.conn, "no-such-id"), [])

    def test_versions_returns_only_the_rows_of_the_record_asked_for(self) -> None:
        self.put("a.md", "one", now=T1)
        self.put("b.md", "other", now=T1)
        rows = records.versions(self.conn, self.record("a.md")["id"])
        self.assertEqual([row["content"] for row in rows], ["one"])

    def test_versions_of_a_tombstoned_record_are_still_returned(self) -> None:
        self.put(content="one", now=T1)
        record_id = self.record()["id"]
        records.tombstone(self.conn, record_id, T2)
        self.assertEqual([row["version"] for row in records.versions(self.conn, record_id)], [1])


class LiveRefsTests(ReadTestCase):
    def test_live_refs_are_the_refs_of_the_live_records_of_a_project_and_kind(self) -> None:
        refs = records.live_refs(self.conn, "p1", "doc")
        self.assertIsInstance(refs, set)
        self.assertEqual(refs, {"a.md", "b.md"})

    def test_live_refs_leave_out_tombstoned_records_and_other_projects_and_kinds(self) -> None:
        self.assertNotIn("gone.md", records.live_refs(self.conn, "p1", "doc"))
        self.assertEqual(records.live_refs(self.conn, "p1", "memory"), {"m.md"})
        self.assertEqual(records.live_refs(self.conn, "p2", "doc"), {"a.md"})

    def test_live_refs_of_no_project_are_asked_for_with_none_or_the_empty_string(self) -> None:
        self.assertEqual(records.live_refs(self.conn, None, "memory"), {"g.md"})
        self.assertEqual(records.live_refs(self.conn, "", "memory"), {"g.md"})

    def test_live_refs_of_an_unknown_project_is_an_empty_set(self) -> None:
        self.assertEqual(records.live_refs(self.conn, "no-such-project", "doc"), set())


class CountsTests(ReadTestCase):
    def test_counts_give_the_live_the_tombstoned_and_the_bytes_per_project_and_kind(self) -> None:
        self.assertEqual(
            records.counts(self.conn),
            [
                {"project_id": "", "kind": "memory", "live": 1, "deleted": 0, "bytes": 6},
                {"project_id": "p1", "kind": "doc", "live": 2, "deleted": 1, "bytes": 8},
                {"project_id": "p1", "kind": "memory", "live": 1, "deleted": 0, "bytes": 3},
                {"project_id": "p2", "kind": "doc", "live": 1, "deleted": 0, "bytes": 7},
            ],
        )

    def test_bytes_sum_size_bytes_over_live_and_tombstoned_records(self) -> None:
        doc = [row for row in records.counts(self.conn) if row["kind"] == "doc"][0]
        live_bytes = sum(row["size_bytes"] for row in records.get(self.conn, "p1", "doc"))
        self.assertEqual(live_bytes, 3)
        self.assertEqual(self.record("gone.md")["size_bytes"], 5)
        self.assertEqual(doc["bytes"], 8)

    def test_bytes_count_utf8_bytes(self) -> None:
        self.put("u.md", "né 日本", project_id="p3", now=T1)
        p3 = [row for row in records.counts(self.conn) if row["project_id"] == "p3"]
        self.assertEqual(
            p3, [{"project_id": "p3", "kind": "doc", "live": 1, "deleted": 0, "bytes": 10}]
        )

    def test_counts_include_a_project_and_kind_with_only_tombstoned_records(self) -> None:
        records.tombstone(self.conn, self.record("a.md", project_id="p2")["id"], T2)
        p2 = [row for row in records.counts(self.conn) if row["project_id"] == "p2"]
        self.assertEqual(
            p2, [{"project_id": "p2", "kind": "doc", "live": 0, "deleted": 1, "bytes": 7}]
        )

    def test_counts_have_no_count_of_redactions(self) -> None:
        self.put("r.md", "text", frontmatter={"redactions": 4}, now=T1)
        for row in records.counts(self.conn):
            with self.subTest(project=row["project_id"], kind=row["kind"]):
                self.assertEqual(sorted(row), ["bytes", "deleted", "kind", "live", "project_id"])


class EmptyStoreReadTests(StoreTestCase):
    def test_counts_of_an_empty_store_is_an_empty_list(self) -> None:
        self.assertEqual(records.counts(self.conn), [])

    def test_get_of_an_empty_store_is_an_empty_list(self) -> None:
        self.assertEqual(records.get(self.conn, include_deleted=True), [])


if __name__ == "__main__":
    unittest.main()
