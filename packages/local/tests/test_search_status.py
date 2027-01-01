"""apt_local.search.status and how a call reports a failure, with a runner that starts nothing."""
from __future__ import annotations

import json
import os
import unittest
from pathlib import Path
from typing import Any, Iterable, List, Sequence, Tuple, Type

from apt_local.search import OnStderr, SearchError, SearchFailed, SearchUnavailable, status

from support import TemporaryDirectoryTestCase

STATUS = {"documents": 2, "passages": 3, "pending": None, "stamp": None, "model": "no --model given"}
DOCUMENTS = [
    {"id": "a", "title": "A", "entries": [{"team": "red"}]},
    {"id": "b", "title": "", "entries": []},
]


def error_event(reason: str) -> str:
    return json.dumps({"event": "error", "reason": reason})


class FakeRunner:
    """Answers with what it is given and records how it was called."""

    def __init__(self, returncode: int = 0, stdout: str = "", stderr: str = "") -> None:
        self.answer = (returncode, stdout, stderr)
        self.calls: List[Tuple[List[str], List[str]]] = []

    def __call__(self, argv: Sequence[str], stdin_lines: Iterable[str], on_stderr: OnStderr) -> Tuple[int, str, str]:
        self.calls.append((list(argv), list(stdin_lines)))
        return self.answer


def printing(*objects: Any) -> FakeRunner:
    return FakeRunner(stdout="".join(json.dumps(value) + "\n" for value in objects))


class SearchTestCase(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.binary = self.tmp / "a folder" / "semantic-search"
        self.binary.parent.mkdir()
        self.binary.touch()
        self.db = self.tmp / "my search.db"


class StatusTests(SearchTestCase):
    def test_runs_status_on_the_database_and_returns_the_printed_object(self) -> None:
        run = printing(STATUS)
        self.assertEqual(status(self.binary, self.db, run=run), STATUS)
        self.assertEqual(run.calls, [([str(self.binary), "status", "--db", str(self.db)], [])])

    def test_the_model_is_passed_only_when_given(self) -> None:
        run = printing(STATUS)
        status(str(self.binary), str(self.db), model=Path("/models/one"), run=run)
        self.assertEqual(run.calls[0][0][1:], ["status", "--db", str(self.db), "--model", "/models/one"])

    def test_ids_are_asked_for_and_returned_only_when_wanted(self) -> None:
        run = printing(STATUS, *DOCUMENTS)
        self.assertEqual(status(self.binary, self.db, ids=True, run=run), {**STATUS, "ids": DOCUMENTS})
        self.assertEqual(run.calls[0][0][1:], ["status", "--db", str(self.db), "--ids"])

    def test_ids_of_an_empty_database_are_an_empty_list(self) -> None:
        self.assertEqual(status(self.binary, self.db, ids=True, run=printing(STATUS))["ids"], [])

    def test_model_and_ids_together(self) -> None:
        run = printing(STATUS)
        status(self.binary, self.db, model="m", ids=True, run=run)
        self.assertEqual(run.calls[0][0][1:], ["status", "--db", str(self.db), "--model", "m", "--ids"])

    def test_a_text_with_a_unicode_line_separator_is_one_line(self) -> None:
        answer = {**STATUS, "model": "one\u2028two\x85three"}
        run = FakeRunner(stdout=json.dumps(answer, ensure_ascii=False) + "\n")
        self.assertEqual(status(self.binary, self.db, run=run), answer)


class UnreadableAnswerTests(SearchTestCase):
    def assert_failed(self, run: FakeRunner, ids: bool = False) -> None:
        with self.assertRaises(SearchFailed) as caught:
            status(self.binary, self.db, ids=ids, run=run)
        self.assertTrue(caught.exception.reason)

    def test_stdout_that_is_not_a_status_line(self) -> None:
        without_documents = {key: value for key, value in STATUS.items() if key != "documents"}
        runs = {
            "nothing": FakeRunner(),
            "text": FakeRunner(stdout="hello\n"),
            "a list": printing([1]),
            "a key missing": printing(without_documents),
            "two lines": printing(STATUS, STATUS),
        }
        for name, run in runs.items():
            with self.subTest(name):
                self.assert_failed(run)

    def test_a_document_line_of_another_shape(self) -> None:
        for line in ({"id": "a", "title": "A"}, {"id": 1, "title": "A", "entries": []}, "a"):
            with self.subTest(line=line):
                self.assert_failed(printing(STATUS, line), ids=True)


class FailureTests(SearchTestCase):
    def failure(self, returncode: int, stderr: str) -> SearchError:
        with self.assertRaises(SearchError) as caught:
            status(self.binary, self.db, run=FakeRunner(returncode, "ignored", stderr))
        return caught.exception

    def test_exit_3_is_unavailable_and_any_other_is_failed(self) -> None:
        expected: List[Tuple[int, Type[SearchError]]] = [
            (3, SearchUnavailable), (1, SearchFailed), (2, SearchFailed), (4, SearchFailed), (-9, SearchFailed),
        ]
        for returncode, error in expected:
            with self.subTest(returncode=returncode):
                failure = self.failure(returncode, error_event("why"))
                self.assertIs(type(failure), error)
                self.assertEqual(failure.reason, "why")
                self.assertEqual(str(failure), "why")

    def test_the_reason_is_the_last_error_events(self) -> None:
        stderr = "\n".join([
            error_event("first"), "not json", error_event("last"), json.dumps({"event": "embedded", "done": 1}), "[1]",
        ])
        self.assertEqual(self.failure(4, stderr).reason, "last")

    def test_with_no_error_event_the_reason_names_the_exit_status(self) -> None:
        self.assertIn("-6", self.failure(-6, "").reason)
        reason = self.failure(-6, "dyld: Library not loaded\n  Reason: no such file\n").reason
        self.assertIn("-6", reason)
        self.assertIn("no such file", reason)

    def test_both_errors_are_search_errors(self) -> None:
        self.assertTrue(issubclass(SearchUnavailable, SearchError))
        self.assertTrue(issubclass(SearchFailed, SearchError))


class MissingCommandTests(SearchTestCase):
    def test_a_path_that_is_no_file_is_unavailable_and_nothing_is_run(self) -> None:
        run = printing(STATUS)
        for path in (self.tmp / "nothing", self.tmp):
            with self.subTest(path=path), self.assertRaises(SearchUnavailable) as caught:
                status(path, self.db, run=run)
            self.assertIn(str(path), caught.exception.reason)
        self.assertEqual(run.calls, [])

    def test_a_file_that_cannot_be_executed_is_unavailable(self) -> None:
        with self.assertRaises(SearchUnavailable):
            status(self.binary, self.db)

    def test_a_bare_name_is_a_file_in_the_working_directory(self) -> None:
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.binary.parent)
        run = printing(STATUS)
        status(self.binary.name, self.db, run=run)
        command = Path(run.calls[0][0][0])
        self.assertTrue(command.is_absolute())
        self.assertTrue(command.samefile(self.binary))


if __name__ == "__main__":
    unittest.main()
