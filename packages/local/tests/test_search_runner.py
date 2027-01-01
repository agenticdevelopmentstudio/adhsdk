"""run_command (apt_local.search) on real child processes: this Python interpreter."""
from __future__ import annotations

import sys
import threading
import unittest
from typing import Iterator, List

from apt_local.search import SearchUnavailable, run_command

from support import TemporaryDirectoryTestCase

LINES = 20_000


def python(source: str, *arguments: str) -> List[str]:
    return [sys.executable, "-I", "-c", source, *arguments]


class RunCommandTests(TemporaryDirectoryTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.threads_before = set(threading.enumerate())

    def assert_no_thread_left(self) -> None:
        self.assertEqual(set(threading.enumerate()) - self.threads_before, set())

    def test_large_input_and_a_chatty_stderr_do_not_deadlock(self) -> None:
        # The child fills stderr before it reads a line, and answers as it reads.
        child = python(
            "import sys\n"
            f"for n in range({LINES}): print('note', n, file=sys.stderr)\n"
            "for line in sys.stdin: print(len(line))\n"
            "sys.exit(7)\n"
        )
        returncode, stdout, stderr = run_command(child, ["x" * 1000] * LINES)
        self.assertEqual(returncode, 7)
        self.assertEqual(stdout, "1001\n" * LINES)
        self.assertEqual(stderr.split("\n"), [f"note {n}" for n in range(LINES)])
        self.assert_no_thread_left()

    def test_each_stderr_line_is_passed_on_as_it_arrives(self) -> None:
        # The child goes on only when the callback has seen its first line.
        seen_file = self.tmp / "seen"
        child = python(
            "import pathlib, sys, time\n"
            "print('first', file=sys.stderr, flush=True)\n"
            "deadline = time.monotonic() + 60\n"
            "while not pathlib.Path(sys.argv[1]).exists():\n"
            "    if time.monotonic() > deadline: sys.exit(9)\n"
            "    time.sleep(0.01)\n"
            "print('second', file=sys.stderr)\n",
            str(seen_file),
        )
        seen: List[str] = []

        def on_stderr(line: str) -> None:
            seen.append(line)
            seen_file.touch()

        returncode, _, stderr = run_command(child, [], on_stderr)
        self.assertEqual(returncode, 0)
        self.assertEqual(seen, ["first", "second"])
        self.assertEqual(stderr, "first\nsecond")

    def test_stdin_is_closed_when_the_lines_are_written(self) -> None:
        child = python("import sys; print(sys.stdin.read().split())")
        self.assertEqual(run_command(child, ["a", "b"]), (0, "['a', 'b']\n", ""))
        self.assertEqual(run_command(child, []), (0, "[]\n", ""))

    def test_a_child_that_ends_without_reading_its_input(self) -> None:
        child = python("import sys; print('done'); sys.exit(4)")
        self.assertEqual(run_command(child, ["x" * 1000] * LINES), (4, "done\n", ""))
        self.assert_no_thread_left()

    def test_a_callback_that_raises_kills_the_child(self) -> None:
        # The child would go on for a minute; the call ends because it is killed.
        alive_file = self.tmp / "alive"
        child = python(
            "import pathlib, sys, time\n"
            "print('go', file=sys.stderr, flush=True)\n"
            "time.sleep(60)\n"
            "pathlib.Path(sys.argv[1]).touch()\n",
            str(alive_file),
        )
        failure = OSError("the callback's own")

        def on_stderr(line: str) -> None:
            raise failure

        with self.assertRaises(OSError) as caught:
            run_command(child, ["x" * 1000] * LINES, on_stderr)
        self.assertIs(caught.exception, failure)
        self.assertFalse(alive_file.exists())
        self.assert_no_thread_left()

    def test_an_input_that_raises_kills_the_child(self) -> None:
        def lines() -> Iterator[str]:
            yield "one"
            raise LookupError("no second line")

        child = python("import sys, time; sys.stdin.readline(); time.sleep(60)")
        with self.assertRaisesRegex(LookupError, "no second line"):
            run_command(child, lines())
        self.assert_no_thread_left()

    def test_text_is_utf_8_and_a_last_line_needs_no_newline(self) -> None:
        child = python(
            "import sys\n"
            "data = sys.stdin.buffer.read().strip()\n"
            "sys.stdout.buffer.write(data)\n"
            "sys.stderr.buffer.write(data + b' \\xff')\n"
        )
        self.assertEqual(run_command(child, ["na\u00efve \u2603"]), (0, "na\u00efve \u2603", "na\u00efve \u2603 \ufffd"))

    def test_a_command_that_cannot_be_started(self) -> None:
        not_executable = self.tmp / "plain.txt"
        not_executable.write_text("text", encoding="utf-8")
        for path in (not_executable, self.tmp / "nothing"):
            with self.subTest(path=path.name), self.assertRaises(SearchUnavailable) as caught:
                run_command([str(path)], [])
            self.assertIn(str(path), caught.exception.reason)


if __name__ == "__main__":
    unittest.main()
