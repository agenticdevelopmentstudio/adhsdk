"""apt_local.search against a built command, on a database under a temporary directory.

Skipped unless ``APT_LOCAL_TEST_SEARCH_BINARY`` is the path of a ``semantic-search``
that ``packages/apple/SemanticSearchCommand/build.py`` gathered. The tests that
embed need a model too: the bundle directory in ``APT_LOCAL_TEST_SEARCH_MODEL``.
"""
from __future__ import annotations

import os
import unittest
from typing import Any, Dict, List, Tuple

from apt_local.search import SearchFailed, index, search, status

from support import TemporaryDirectoryTestCase

BINARY = os.environ.get("APT_LOCAL_TEST_SEARCH_BINARY", "")
MODEL = os.environ.get("APT_LOCAL_TEST_SEARCH_MODEL", "")

DOCUMENTS: List[Dict[str, Any]] = [
    {"id": "bread", "title": "Bread", "content": "Knead the dough, let it rise, then bake it.",
     "entries": [{"shelf": "kitchen", "written": "2026-03-01"}, {"shelf": "archive"}]},
    {"id": "sails", "title": "Sails", "content": "Trim the sails when the wind turns.",
     "entries": [{"shelf": "harbour"}]},
    {"id": "na\u00efve", "title": "", "content": "A text with no title \u2603.",
     "entries": [{"shelf": "caf\u00e9", "written": "2026-05-01"}]},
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


@unittest.skipUnless(
    BINARY and MODEL, "APT_LOCAL_TEST_SEARCH_BINARY and APT_LOCAL_TEST_SEARCH_MODEL are not both set"
)
class LiveQueryTests(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.db = self.tmp / "search.db"
        index(BINARY, self.db, MODEL, DOCUMENTS)

    def test_a_semantic_query_finds_the_document_whose_text_it_is_first(self) -> None:
        for document in DOCUMENTS:
            with self.subTest(document=document["id"]):
                query = {"id": "q", "text": document["content"], "mode": "semantic"}
                (answer,) = search(BINARY, self.db, [query], model=MODEL)
                first = answer["hits"][0]
                self.assertEqual(first["document_id"], document["id"])
                self.assertIsInstance(first["similarity"], float)
                self.assertEqual(first["entries"], document["entries"])

    def test_a_keyword_query_with_a_where_gives_the_passing_entry_alone(self) -> None:
        both = {"id": "both", "text": "the", "mode": "keyword"}
        kitchen = {**both, "id": "kitchen", "where": {"shelf": ["kitchen"]}}
        everything, filtered = search(BINARY, self.db, [both, kitchen])
        self.assertEqual({hit["document_id"] for hit in everything["hits"]}, {"bread", "sails"})
        self.assertEqual(
            [(hit["document_id"], hit["entries"]) for hit in filtered["hits"]],
            [("bread", [{"shelf": "kitchen", "written": "2026-03-01"}])])
        self.assertIsNone(filtered["hits"][0]["similarity"])

    def test_a_combined_query_with_terms_and_a_range(self) -> None:
        query = {
            "id": "q", "text": "baking", "terms": ["dough", "sails"], "range": {"written": {"from": "2026-04"}}}
        (answer,) = search(BINARY, self.db, [query], model=MODEL)
        # Two of these entries have no `written`, and the third is late enough.
        self.assertEqual(
            {hit["document_id"]: hit["entries"] for hit in answer["hits"]},
            {"bread": [{"shelf": "archive"}], "sails": [{"shelf": "harbour"}],
             "na\u00efve": [{"shelf": "caf\u00e9", "written": "2026-05-01"}]})

    def test_the_status_after_indexing(self) -> None:
        answer = status(BINARY, self.db, model=MODEL)
        self.assertEqual(answer["pending"], 0)
        self.assertIsNotNone(answer["stamp"])

    def test_a_query_the_command_refuses(self) -> None:
        good = {"id": "a", "text": "x", "mode": "keyword"}
        with self.assertRaises(SearchFailed) as caught:
            search(BINARY, self.db, [good, {**good, "id": "b", "limit": 0}])
        self.assertIn("line 2", caught.exception.reason)
        with self.assertRaises(SearchFailed) as caught:
            search(BINARY, self.db, [{"id": "a", "text": "x"}])
        self.assertIn("--model", caught.exception.reason)


if __name__ == "__main__":
    unittest.main()
