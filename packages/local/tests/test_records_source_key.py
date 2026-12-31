"""A record's source_key: <scope>:<kind>:<ref> (apt_local.records.upsert)."""
from __future__ import annotations

import unittest

from support import T1, T2, StoreTestCase


class SourceKeyTests(StoreTestCase):
    def test_a_scope_the_caller_passes_is_the_scope(self) -> None:
        self.put("R.md", project_id="", kind="doc", scope="abc123")
        self.assertEqual(self.record("R.md", project_id="")["source_key"], "abc123:doc:R.md")

    def test_with_no_scope_the_scope_is_the_project(self) -> None:
        self.put("R.md", project_id="p1", kind="doc")
        self.assertEqual(self.record("R.md")["source_key"], "p1:doc:R.md")

    def test_with_no_scope_and_no_project_the_scope_is_global(self) -> None:
        self.put("m.md", project_id="", kind="memory")
        self.assertEqual(
            self.record("m.md", project_id="", kind="memory")["source_key"], "global:memory:m.md"
        )

    def test_a_project_of_none_also_gives_global(self) -> None:
        self.put("m.md", project_id=None, kind="memory")
        self.assertEqual(
            self.record("m.md", project_id="", kind="memory")["source_key"], "global:memory:m.md"
        )

    def test_a_scope_passed_wins_over_the_project(self) -> None:
        self.put("R.md", project_id="p1", kind="doc", scope="abc123")
        self.assertEqual(self.record("R.md")["source_key"], "abc123:doc:R.md")

    def test_an_empty_scope_is_no_scope(self) -> None:
        self.put("R.md", project_id="p1", kind="doc", scope="")
        self.assertEqual(self.record("R.md")["source_key"], "p1:doc:R.md")

    def test_a_ref_with_colons_is_kept_whole(self) -> None:
        self.put("session:2026:01.md", project_id="p1", kind="transcript", scope="abc123")
        self.assertEqual(
            self.record("session:2026:01.md", kind="transcript")["source_key"],
            "abc123:transcript:session:2026:01.md",
        )

    def test_a_later_upsert_with_another_scope_leaves_the_source_key(self) -> None:
        self.put("R.md", "one", scope="abc123", now=T1)
        self.assertEqual(self.put("R.md", "one", scope="other", now=T2), "unchanged")
        self.assertEqual(self.record("R.md")["source_key"], "abc123:doc:R.md")
        self.assertEqual(self.put("R.md", "two", scope="other", now=T2), "updated")
        self.assertEqual(self.record("R.md")["source_key"], "abc123:doc:R.md")

    def test_the_record_is_found_by_its_source_key(self) -> None:
        self.put("R.md", scope="abc123")
        self.put("S.md", scope="abc123")
        rows = self.conn.execute(
            "SELECT ref FROM records WHERE source_key = ?", ("abc123:doc:R.md",)
        ).fetchall()
        self.assertEqual([row["ref"] for row in rows], ["R.md"])

    def test_two_projects_with_one_scope_have_the_same_source_key_for_a_ref(self) -> None:
        self.put("R.md", project_id="p1", scope="abc123")
        self.put("R.md", project_id="p2", scope="abc123")
        keys = {row["source_key"] for row in self.conn.execute("SELECT source_key FROM records")}
        self.assertEqual(keys, {"abc123:doc:R.md"})


if __name__ == "__main__":
    unittest.main()
