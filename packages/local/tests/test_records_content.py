"""Content kept byte-exact, with its SHA-256 and its UTF-8 byte count (apt_local.records)."""
from __future__ import annotations

import hashlib
import unittest
from typing import Any, Dict

from apt_local import records

from support import T1, T2, StoreTestCase

EMPTY_SHA256 = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"


class ContentTestCase(StoreTestCase):
    def stored(self, content: str) -> Dict[str, Any]:
        """Upsert the content, then read the record back on another connection."""
        self.put(content=content, now=T1)
        self.conn.commit()
        other = self.open(self.path)
        rows = records.get(other, "p1", "doc")
        self.assertEqual(len(rows), 1)
        return rows[0]

    def assert_round_trips(self, content: str) -> None:
        data = content.encode("utf-8")
        record = self.stored(content)
        self.assertEqual(record["content"].encode("utf-8"), data)
        self.assertEqual(record["content_hash"], hashlib.sha256(data).hexdigest())
        self.assertEqual(record["size_bytes"], len(data))


class ByteExactTests(ContentTestCase):
    def test_crlf_line_endings_read_back_with_the_same_bytes(self) -> None:
        content = "first\r\nsecond\r\nthird\r\n"
        record = self.stored(content)
        self.assertEqual(record["content"].encode("utf-8"), b"first\r\nsecond\r\nthird\r\n")
        self.assertEqual(record["size_bytes"], 22)

    def test_trailing_spaces_and_no_final_newline_read_back_with_the_same_bytes(self) -> None:
        content = "a line   \nlast line with spaces  "
        record = self.stored(content)
        self.assertEqual(record["content"].encode("utf-8"), content.encode("utf-8"))
        self.assertTrue(record["content"].endswith("spaces  "))

    def test_multi_byte_characters_read_back_the_same(self) -> None:
        content = "né 日本"
        record = self.stored(content)
        self.assertEqual(record["content"], content)
        self.assertEqual(record["content"].encode("utf-8"), content.encode("utf-8"))

    def test_size_bytes_is_the_utf8_byte_count_not_the_character_count(self) -> None:
        content = "né 日本"
        record = self.stored(content)
        self.assertEqual(len(content), 5)
        self.assertEqual(record["size_bytes"], 10)
        self.assertEqual(record["size_bytes"], len(content.encode("utf-8")))

    def test_content_hash_is_the_sha256_hex_of_the_utf8_bytes(self) -> None:
        content = "né 日本\r\n"
        record = self.stored(content)
        self.assertEqual(
            record["content_hash"], hashlib.sha256(content.encode("utf-8")).hexdigest()
        )
        self.assertEqual(len(record["content_hash"]), 64)

    def test_empty_content_is_stored_with_the_hash_of_zero_bytes_and_size_0(self) -> None:
        self.assertEqual(self.put(content="", now=T1), "inserted")
        record = self.record()
        self.assertEqual(record["content"], "")
        self.assertEqual(record["content_hash"], hashlib.sha256(b"").hexdigest())
        self.assertEqual(record["content_hash"], EMPTY_SHA256)
        self.assertEqual(record["size_bytes"], 0)

    def test_bare_cr_tabs_leading_blank_lines_and_control_characters_survive(self) -> None:
        self.assert_round_trips("\n\n\tindented\rbare cr\x0bvt\x0cff\x1b[0m\x7f end")

    def test_an_astral_plane_character_counts_four_bytes(self) -> None:
        content = "ok \U0001F600"
        record = self.stored(content)
        self.assertEqual(record["content"], content)
        self.assertEqual(record["size_bytes"], 7)

    def test_a_byte_order_mark_is_kept(self) -> None:
        content = "\ufeff# Title\n"
        record = self.stored(content)
        self.assertEqual(record["content"].encode("utf-8"), b"\xef\xbb\xbf# Title\n")
        self.assertEqual(record["size_bytes"], 11)

    def test_content_of_a_few_megabytes_round_trips(self) -> None:
        self.assert_round_trips("0123456789 abcdé\r\n" * 150_000)

    def test_a_final_newline_is_neither_added_nor_removed(self) -> None:
        self.put("with.md", "text\n")
        self.put("without.md", "text")
        self.assertEqual(self.record("with.md")["content"], "text\n")
        self.assertEqual(self.record("without.md")["content"], "text")
        self.assertNotEqual(
            self.record("with.md")["content_hash"], self.record("without.md")["content_hash"]
        )


class HashOfContentAloneTests(StoreTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.put(content="body", now=T1, title="First", frontmatter={"n": 1})
        self.before = self.record()

    def test_a_change_to_the_title_alone_leaves_content_hash_unchanged(self) -> None:
        self.assertEqual(self.put(content="body", now=T2, title="Second"), "unchanged")
        after = self.record()
        self.assertEqual(after["title"], "Second")
        self.assertEqual(after["content_hash"], self.before["content_hash"])
        self.assertEqual(after["size_bytes"], self.before["size_bytes"])

    def test_a_change_to_the_frontmatter_alone_leaves_content_hash_unchanged(self) -> None:
        self.assertEqual(
            self.put(content="body", now=T2, title="First", frontmatter={"n": 2, "more": "x"}),
            "unchanged",
        )
        after = self.record()
        self.assertEqual(after["frontmatter"], {"n": 2, "more": "x"})
        self.assertEqual(after["content_hash"], self.before["content_hash"])

    def test_two_records_with_the_same_content_have_the_same_hash(self) -> None:
        self.put("b.md", "body", title="Other", frontmatter={"z": 9})
        self.assertEqual(self.record("b.md")["content_hash"], self.before["content_hash"])


class VersionContentTests(StoreTestCase):
    def test_a_version_row_keeps_the_content_bytes_hash_and_size(self) -> None:
        first = "né 日本\r\ntrailing  "
        second = "\ufeffsecond \U0001F600"
        self.put(content=first, now=T1)
        self.put(content=second, now=T2)
        rows = records.versions(self.conn, self.record()["id"])
        for row, content in zip(rows, (first, second)):
            data = content.encode("utf-8")
            with self.subTest(version=row["version"]):
                self.assertEqual(row["content"].encode("utf-8"), data)
                self.assertEqual(row["content_hash"], hashlib.sha256(data).hexdigest())
                self.assertEqual(row["size_bytes"], len(data))


if __name__ == "__main__":
    unittest.main()
