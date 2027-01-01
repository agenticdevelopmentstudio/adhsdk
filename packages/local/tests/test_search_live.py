"""apt_local.search against a built command, on a database under a temporary directory.

Skipped unless ``APT_LOCAL_TEST_SEARCH_BINARY`` is the path of a ``semantic-search``
that ``packages/apple/SemanticSearchCommand/build.py`` gathered.
"""
from __future__ import annotations

import os
import unittest

from apt_local.search import SearchFailed, status

from support import TemporaryDirectoryTestCase

BINARY = os.environ.get("APT_LOCAL_TEST_SEARCH_BINARY", "")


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


if __name__ == "__main__":
    unittest.main()
