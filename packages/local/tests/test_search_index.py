"""apt_local.search.index, with a runner that starts nothing and a clock the test sets."""
from __future__ import annotations

import json
import unittest
from typing import Any, Dict, Iterator, List, Optional, Sequence, Tuple, Type

from apt_local.search import SearchError, SearchFailed, SearchUnavailable, index

from search_support import FakeRunner, SearchTestCase, error_event, printing

SUMMARY = {"added": 2, "embedded": 3, "pending": 0, "removed": 1, "seconds": 0.25, "unchanged": 4}
MODEL = "/models/a model"


def embedded(done: Any, pending: Any) -> str:
    return json.dumps({"event": "embedded", "done": done, "pending": pending})


class IndexCallTests(SearchTestCase):
    def test_runs_index_with_one_line_per_document_in_order_and_returns_the_summary(self) -> None:
        documents: List[Dict[str, Any]] = [
            {"id": "z", "title": "Z", "content": "na\u00efve \u2603\nsecond line", "entries": [{"team": "red"}]},
            {"id": "a", "title": "A"},
            {"id": "m", "title": "M", "content": None, "entries": []},
        ]
        run = printing(SUMMARY)

        self.assertEqual(index(self.binary, self.db, MODEL, documents, run=run), SUMMARY)

        ((argv, lines),) = run.calls
        self.assertEqual(argv, [str(self.binary), "index", "--db", str(self.db), "--model", MODEL])
        self.assertEqual([json.loads(line) for line in lines], documents)
        self.assertFalse([line for line in lines if "\n" in line])

    def test_strings_that_differ_only_in_unicode_form_are_sent_as_given(self) -> None:
        names = ["caf\u00e9", "cafe\u0301"]
        documents = [
            {"id": name, "title": name, "content": name, "entries": [{other: other} for other in names]}
            for name in names
        ]
        run = printing(SUMMARY)
        index(self.binary, self.db, MODEL, documents, run=run)
        self.assertEqual([json.loads(line) for line in run.calls[0][1]], documents)

    def test_no_documents_still_run_the_command(self) -> None:
        run = printing(SUMMARY)
        self.assertEqual(index(self.binary, self.db, MODEL, [], run=run), SUMMARY)
        self.assertEqual(run.calls[0][1], [])

    def test_documents_that_raise_do_so_before_the_command_is_run(self) -> None:
        def documents() -> Iterator[Dict[str, Any]]:
            yield {"id": "a", "title": "A", "content": "x"}
            raise LookupError("no second document")

        run = printing(SUMMARY)
        with self.assertRaisesRegex(LookupError, "no second document"):
            index(self.binary, self.db, MODEL, documents(), run=run)
        with self.assertRaises(TypeError):
            index(self.binary, self.db, MODEL, [{"id": "a", "title": "A", "content": b"bytes"}], run=run)
        self.assertEqual(run.calls, [])

    def test_stdout_that_is_not_one_summary(self) -> None:
        without_added = {key: value for key, value in SUMMARY.items() if key != "added"}
        runs = {
            "nothing": FakeRunner(),
            "text": FakeRunner(stdout="hello\n"),
            "a list": printing([1]),
            "a number": printing(7),
            "a string": printing("added"),
            "a key missing": printing(without_added),
            "two lines": printing(SUMMARY, SUMMARY),
        }
        for name, run in runs.items():
            with self.subTest(name), self.assertRaises(SearchFailed) as caught:
                index(self.binary, self.db, MODEL, [], run=run)
            self.assertTrue(caught.exception.reason)

    def test_exit_3_is_unavailable_and_any_other_is_failed(self) -> None:
        expected: List[Tuple[int, Type[SearchError]]] = [
            (3, SearchUnavailable), (1, SearchFailed), (2, SearchFailed), (4, SearchFailed), (-9, SearchFailed),
        ]
        for returncode, error in expected:
            run = FakeRunner(returncode, json.dumps(SUMMARY), embedded(1, 2) + "\n" + error_event("why"))
            with self.subTest(returncode=returncode), self.assertRaises(SearchError) as caught:
                index(self.binary, self.db, MODEL, [], run=run)
            self.assertIs(type(caught.exception), error)
            self.assertEqual(caught.exception.reason, "why")

    def test_a_command_that_is_not_there_is_unavailable_and_nothing_is_run(self) -> None:
        run = printing(SUMMARY)
        with self.assertRaises(SearchUnavailable):
            index(self.tmp / "nothing", self.db, MODEL, [], run=run)
        self.assertEqual(run.calls, [])


class ProgressTests(SearchTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.now = 1000.0
        # (the time of the call, done, pending)
        self.seen: List[Tuple[float, int, int]] = []

    def relay(
        self, events: Sequence[Tuple[float, str]], interval: Optional[float], ends_at: float = 0, returncode: int = 0
    ) -> None:
        """Run index while the command writes each line at its time and ends at ``ends_at``, in seconds from 1000."""

        def set_time(position: int) -> None:
            self.now = 1000.0 + events[position][0]

        def run(argv: Any, lines: Any, on_stderr: Any) -> Tuple[int, str, str]:
            stderr = "\n".join(line for _, line in events)
            answer = FakeRunner(returncode, json.dumps(SUMMARY), stderr, set_time)(argv, lines, on_stderr)
            self.now = 1000.0 + ends_at
            return answer

        index(
            self.binary, self.db, MODEL, [], run=run, clock=lambda: self.now, progress_interval=interval,
            on_progress=lambda done, pending: self.seen.append((self.now - 1000.0, done, pending)),
        )

    def test_each_embedded_event_is_passed_on_and_no_other_line(self) -> None:
        lines = [
            embedded(64, 70), "not json", "", "[1]", "7", json.dumps({"event": "done", "done": 1, "pending": 1}),
            json.dumps({"event": "embedded", "done": 1}), json.dumps({"event": "embedded", "pending": 1}),
            embedded("1", 2), embedded(1, None), embedded(1.5, 2), embedded(True, 2), error_event("no"),
            embedded(134, 0),
        ]
        self.relay([(0, line) for line in lines], interval=None)
        self.assertEqual(self.seen, [(0, 64, 70), (0, 134, 0)])

    def test_with_no_callback_progress_is_ignored(self) -> None:
        run = FakeRunner(0, json.dumps(SUMMARY), embedded(1, 0))
        self.assertEqual(index(self.binary, self.db, MODEL, [], run=run, progress_interval=5), SUMMARY)

    def test_at_most_one_call_per_interval_and_the_last_when_the_command_has_ended(self) -> None:
        events = [(second, embedded(second, 100 - second)) for second in (0, 4, 9, 10, 15, 19)]
        self.relay(events, interval=10, ends_at=19.5)
        self.assertEqual(self.seen, [(0, 0, 100), (10, 10, 90), (19.5, 19, 81)])

    def test_a_last_event_that_was_passed_on_is_not_repeated(self) -> None:
        self.relay([(0, embedded(1, 2)), (5, embedded(2, 1)), (10, embedded(3, 0))], interval=10, ends_at=30)
        self.assertEqual(self.seen, [(0, 1, 2), (10, 3, 0)])

    def test_a_held_event_is_passed_on_when_the_command_failed_too(self) -> None:
        with self.assertRaises(SearchFailed):
            self.relay([(0, embedded(1, 2)), (1, embedded(2, 1))], interval=10, ends_at=2, returncode=4)
        self.assertEqual(self.seen, [(0, 1, 2), (2, 2, 1)])


if __name__ == "__main__":
    unittest.main()
