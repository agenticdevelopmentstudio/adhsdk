"""What the search client's tests share: a runner that starts nothing."""
from __future__ import annotations

import json
from typing import Any, Callable, Iterable, List, Optional, Sequence, Tuple

from apt_local.search import OnStderr

from support import TemporaryDirectoryTestCase


def error_event(reason: str) -> str:
    return json.dumps({"event": "error", "reason": reason})


class FakeRunner:
    """Answers with what it is given and records how it was called.

    Each line of ``stderr`` is passed to ``on_stderr``, as ``run_command`` does,
    after ``before_line`` is called with its position.
    """

    def __init__(
        self, returncode: int = 0, stdout: str = "", stderr: str = "",
        before_line: Optional[Callable[[int], None]] = None,
    ) -> None:
        self.answer = (returncode, stdout, stderr)
        self.before_line = before_line
        self.calls: List[Tuple[List[str], List[str]]] = []

    def __call__(self, argv: Sequence[str], stdin_lines: Iterable[str], on_stderr: OnStderr) -> Tuple[int, str, str]:
        self.calls.append((list(argv), list(stdin_lines)))
        for position, line in enumerate(self.answer[2].splitlines()):
            if self.before_line is not None:
                self.before_line(position)
            if on_stderr is not None:
                on_stderr(line)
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
