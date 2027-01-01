"""apt_local.search.search, with a runner that starts nothing."""
from __future__ import annotations

import copy
import json
import unittest
from pathlib import Path
from typing import Any, Dict, Iterator, List, Type

from apt_local.search import SearchError, SearchFailed, SearchUnavailable, run_command, search

from search_support import FakeRunner, SearchTestCase, error_event, printing

QUERIES: List[Dict[str, Any]] = [
    {"id": "z", "text": "na\u00efve \u2603 \U0001f600\n\"second\" line", "mode": "keyword"},
    {"id": "a", "text": "x", "terms": ["y"], "mode": "combined", "limit": 3, "where": {"team": ["a", "b"]},
     "range": {"day": {"from": "2026-01", "to": "2026-03"}}},
]


def hit(document: str = "d") -> Dict[str, Any]:
    return {"document_id": document, "chunk": 0, "similarity": None, "content": "text", "entries": [{"team": "a"}]}


def result(query_id: Any, *hits: Any) -> Dict[str, Any]:
    return {"id": query_id, "hits": list(hits)}


class SearchCallTests(SearchTestCase):
    def test_runs_search_with_one_line_per_query_and_returns_the_results_in_order(self) -> None:
        answers = [result("z", hit("one"), hit("two")), result("a")]
        queries = copy.deepcopy(QUERIES)
        run = printing(*answers)

        self.assertEqual(search(self.binary, self.db, queries, run=run), answers)

        ((argv, lines),) = run.calls
        self.assertEqual(argv, [str(self.binary), "search", "--db", str(self.db)])
        self.assertEqual([json.loads(line) for line in lines], QUERIES)
        self.assertFalse([line for line in lines if "\n" in line])
        self.assertEqual(queries, QUERIES)

    def test_the_model_is_passed_only_when_given(self) -> None:
        for model in ("/models/a mod\u00e8le", Path("/models/a mod\u00e8le")):
            run = printing(result("z"), result("a"))
            search(str(self.binary), str(self.db), QUERIES, model=model, run=run)
            self.assertEqual(
                run.calls[0][0],
                [str(self.binary), "search", "--db", str(self.db), "--model", "/models/a mod\u00e8le"])

    def test_queries_may_be_any_iterable(self) -> None:
        answers = [result("z"), result("a")]
        self.assertEqual(search(self.binary, self.db, iter(QUERIES), run=printing(*answers)), answers)
        self.assertEqual(search(self.binary, self.db, tuple(QUERIES), run=printing(*answers)), answers)

    def test_no_query_starts_nothing(self) -> None:
        run = printing()
        self.assertEqual(search(self.binary, self.db, [], run=run), [])
        self.assertEqual(search(self.binary, self.db, iter(()), run=run), [])
        self.assertEqual(search(self.tmp / "nothing here", self.db, []), [])
        self.assertEqual(run.calls, [])

    def test_queries_that_raise_do_so_before_the_command_is_run(self) -> None:
        def queries() -> Iterator[Dict[str, Any]]:
            yield QUERIES[0]
            raise LookupError("no second query")

        run = printing()
        with self.assertRaisesRegex(LookupError, "no second query"):
            search(self.binary, self.db, queries(), run=run)
        with self.assertRaises(TypeError):
            search(self.binary, self.db, [{"id": "a", "text": b"bytes"}], run=run)
        self.assertEqual(run.calls, [])


class SearchAnswerTests(SearchTestCase):
    def assert_failed(self, run: FakeRunner, failure: Type[SearchError] = SearchFailed) -> str:
        with self.assertRaises(failure) as caught:
            search(self.binary, self.db, QUERIES, run=run)
        self.assertIs(type(caught.exception), failure)
        return caught.exception.reason

    def test_results_that_are_not_the_queries_in_order(self) -> None:
        for ids in ([], ["z"], ["a", "z"], ["z", "a", "a"], ["z", "z"], ["z", "other"], ["z", "a", "other"]):
            with self.subTest(ids=ids):
                self.assertIn("each query", self.assert_failed(printing(*[result(name) for name in ids])))

    def test_an_id_in_the_other_unicode_form_is_another_id(self) -> None:
        with self.assertRaises(SearchFailed):
            search(self.binary, self.db, [{"id": "caf\u00e9", "text": "x"}], run=printing(result("cafe\u0301")))

    def test_results_of_another_shape(self) -> None:
        without_entries = {key: value for key, value in hit().items() if key != "entries"}
        for answer in (
            [], "text", None, {"hits": []}, {"id": "z"}, result(1), {"id": "z", "hits": {}}, result("z", "hit"),
            result("z", hit(), without_entries),
        ):
            with self.subTest(answer=answer):
                self.assertIn("malformed", self.assert_failed(printing(answer, result("a"))))
        self.assertIn("not JSON", self.assert_failed(FakeRunner(stdout="text\n")))

    def test_an_exit_status_is_a_failure_with_the_commands_reason(self) -> None:
        for status, failure in ((3, SearchUnavailable), (2, SearchFailed), (4, SearchFailed), (1, SearchFailed)):
            with self.subTest(status=status):
                stderr = "\n".join([error_event("first"), "noise", error_event("last")])
                self.assertEqual(self.assert_failed(FakeRunner(status, stderr=stderr), failure), "last")
        self.assertIn("1", self.assert_failed(FakeRunner(1)))

    def test_a_command_that_is_not_there(self) -> None:
        with self.assertRaises(SearchUnavailable):
            search(self.tmp / "nothing here", self.db, QUERIES, run=run_command)


if __name__ == "__main__":
    unittest.main()
