"""apt_local.search against a built command, on a database under a temporary directory.

Skipped unless ``APT_LOCAL_TEST_SEARCH_BINARY`` is the path of a ``semantic-search``
that ``packages/apple/SemanticSearchCommand/build.py`` gathered. The tests that
embed need a model too: the bundle directory in ``APT_LOCAL_TEST_SEARCH_MODEL``.
"""
from __future__ import annotations

import os
import unittest
from typing import Any, Dict, List, Tuple

from apt_local.search import SearchFailed, index, status

from support import TemporaryDirectoryTestCase

BINARY = os.environ.get("APT_LOCAL_TEST_SEARCH_BINARY", "")
MODEL = os.environ.get("APT_LOCAL_TEST_SEARCH_MODEL", "")

DOCUMENTS: List[Dict[str, Any]] = [
    {"id": "bread", "title": "Bread", "content": "Knead the dough, let it rise, then bake it.",
     "entries": [{"shelf": "kitchen", "written": "2026-03-01"}, {"shelf": "archive"}]},
    {"id": "sails", "title": "Sails", "content": "Trim the sails when the wind turns.",
     "entries": [{"shelf": "harbour"}]},
    {"id": "na\u00efve", "title": "", "content": "A text with no title \u2603.", "entries": []},
]


@unittest.skipUnless(BINARY, "APT_LOCAL_TEST_SEARCH_BINARY is not set")
class LiveSearchTests(TemporaryDirectoryTestCase):
    def test_status_of_a_new_database(self) -> None:
        answer = status(BINARY, self.tmp / "search.db")
        self.assertEqual(answer["documents"], 0)
        self.assertEqual(answer["passages"], 0)
        self.assertIsNone(answer["pending"])
        self.assertIsNone(answer["stamp"])

    def test_a_database_that_cannot_be_opened(self) -> None:
        with self.assertRaises(SearchFailed) as caught:
            status(BINARY, self.tmp / "missing" / "search.db")
        self.assertIn("missing", caught.exception.reason)


@unittest.skipUnless(
    BINARY and MODEL, "APT_LOCAL_TEST_SEARCH_BINARY and APT_LOCAL_TEST_SEARCH_MODEL are not both set"
)
class LiveIndexTests(TemporaryDirectoryTestCase):
    def test_indexed_documents_and_their_entries_come_back(self) -> None:
        db = self.tmp / "search.db"
        progress: List[Tuple[int, int]] = []

        summary = index(
            BINARY, db, MODEL, DOCUMENTS, on_progress=lambda done, pending: progress.append((done, pending)))

        self.assertEqual(summary["added"], 3)
        self.assertEqual(summary["embedded"], 3)
        self.assertEqual(summary["pending"], 0)
        self.assertEqual(progress, [(3, 0)])
        held = status(BINARY, db, ids=True)
        self.assertEqual(held["documents"], 3)
        self.assertEqual(held["ids"], [
            {key: document[key] for key in ("id", "title", "entries")}
            for document in sorted(DOCUMENTS, key=lambda document: document["id"])
        ])

    def test_a_line_the_command_refuses(self) -> None:
        with self.assertRaises(SearchFailed) as caught:
            index(BINARY, self.tmp / "search.db", MODEL, [{"id": "a", "title": "A"}])
        self.assertIn("line 1", caught.exception.reason)

    def test_both_unicode_forms_of_a_field_name(self) -> None:
        db = self.tmp / "search.db"
        both: Dict[str, Any] = {"caf\u00e9": "1", "cafe\u0301": "2"}
        document: Dict[str, Any] = {"id": "a", "title": "A", "content": "x", "entries": [both]}
        with self.assertRaises(SearchFailed) as caught:
            index(BINARY, db, MODEL, [document])
        self.assertIn("twice", caught.exception.reason)
        self.assertFalse(db.exists())

        document["entries"] = [{name: value} for name, value in both.items()]
        index(BINARY, db, MODEL, [document])
        self.assertEqual(status(BINARY, db, ids=True)["ids"][0]["entries"], document["entries"])


if __name__ == "__main__":
    unittest.main()
