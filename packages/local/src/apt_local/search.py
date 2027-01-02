"""Run the ``semantic-search`` command and read its answers.

One function per operation the command has, each running it once. The caller
passes the path of the command, of the database and of the model; nothing here
looks for them. Spec: ``cookbook/ingredients/apt-local/search-client``, and for
what the command reads and prints ``cookbook/ingredients/semantic-search/search-command``.
"""
from __future__ import annotations

import json
import subprocess
import threading
import time
from pathlib import Path
from typing import Any, Callable, Dict, Iterable, List, Mapping, Optional, Sequence, Tuple, Union

PathLike = Union[str, Path]
OnStderr = Optional[Callable[[str], None]]
# (passages that waited when this run began embedding and no longer do, passages that still wait)
OnProgress = Callable[[int, int], None]
# (command and arguments, stdin's lines, called with each stderr line) -> (exit status, stdout, stderr)
Runner = Callable[[Sequence[str], Iterable[str], OnStderr], Tuple[int, str, str]]

# The command's exit status when its embedding model cannot be loaded or used.
EXIT_MODEL = 3
SUMMARY_KEYS = ("added", "removed", "unchanged", "embedded", "pending", "seconds")
HIT_KEYS = ("document_id", "chunk", "similarity", "content", "entries")
STATUS_KEYS = ("documents", "passages", "pending", "stamp", "model")


class SearchError(Exception):
    """A call that got no answer; ``reason`` says why."""

    def __init__(self, reason: str) -> None:
        super().__init__(reason)
        self.reason = reason


class SearchUnavailable(SearchError):
    """There is no command to run, or it cannot use its model."""


class SearchFailed(SearchError):
    """The command ran and failed, or answered something unreadable."""


def run_command(
    argv: Sequence[str], stdin_lines: Iterable[str], on_stderr: OnStderr = None
) -> Tuple[int, str, str]:
    """Run ``argv`` once and wait for it: its exit status, stdout and stderr.

    Stdin and stdout each have a thread while this one reads stderr: a pipe
    nobody serves fills up, and then the command and its caller wait for each
    other.
    """
    try:
        process = subprocess.Popen(
            list(argv), stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            encoding="utf-8", errors="replace",
        )
    except OSError as err:
        raise SearchUnavailable(f"{argv[0]} could not be started: {err}") from err
    assert process.stdin and process.stdout and process.stderr  # all three are pipes
    stdin, stdout, stderr = process.stdin, process.stdout, process.stderr
    outputs: List[str] = []
    feed_errors: List[BaseException] = []

    def feed() -> None:
        try:
            for line in stdin_lines:
                try:
                    stdin.write(line + "\n")
                except BrokenPipeError:
                    break  # the command closed its end; its exit status says why
        except BaseException as err:  # raised again on the caller's thread
            feed_errors.append(err)
            process.kill()  # half an input must not be taken for a whole one
        finally:
            try:
                stdin.close()
            except BrokenPipeError:
                pass

    threads = [
        threading.Thread(target=feed, daemon=True),
        threading.Thread(target=lambda: outputs.append(stdout.read()), daemon=True),
    ]
    for thread in threads:
        thread.start()
    errors: List[str] = []
    try:
        for line in stderr:
            line = line.rstrip("\n")
            errors.append(line)
            if on_stderr is not None:
                on_stderr(line)
    except BaseException:
        process.kill()
        raise
    finally:
        returncode = process.wait()
        for thread in threads:
            thread.join()
        stdout.close()
        stderr.close()
    if feed_errors:
        raise feed_errors[0]
    return returncode, "".join(outputs), "\n".join(errors)


def index(
    binary: PathLike, db: PathLike, model: PathLike, documents: Iterable[Mapping[str, Any]], *,
    on_progress: Optional[OnProgress] = None, progress_interval: Optional[float] = None,
    clock: Callable[[], float] = time.monotonic, run: Runner = run_command,
) -> Dict[str, Any]:
    """Make the database hold ``documents`` and no others; the command's summary.

    Each document is one index line of the command: ``id``, ``title``,
    ``content`` and ``entries``. ``on_progress(done, pending)`` follows the
    embedding, no more often than every ``progress_interval`` seconds but for
    the last call (``_Progress``).
    """
    # Here and not as they are written, which is on another thread: a generator
    # that reads a SQLite connection works only on its own.
    lines = [json.dumps(document) for document in documents]
    progress = _Progress(on_progress, progress_interval, clock) if on_progress is not None else None
    answers = _call(binary, ["index", "--db", str(db), "--model", str(model)], lines, run, progress)
    if len(answers) != 1 or not _has_keys(answers[0], SUMMARY_KEYS):
        raise SearchFailed("semantic-search index did not print one summary line")
    return answers[0]


class _Progress:
    """Passes the command's ``embedded`` events on, at most one per interval.

    An event that comes too soon is held, and a newer one takes its place.
    ``end`` passes on the one still held when the command has ended.
    """

    def __init__(self, callback: OnProgress, interval: Optional[float], clock: Callable[[], float]) -> None:
        self._callback = callback
        self._interval = interval
        self._clock = clock
        self._last_call: Optional[float] = None
        self._held: Optional[Tuple[int, int]] = None

    def line(self, text: str) -> None:
        """Take one stderr line of the command."""
        counts = _embedded_counts(text)
        if counts is None:
            return
        if self._interval is not None:
            now = self._clock()
            if self._last_call is not None and now - self._last_call < self._interval:
                self._held = counts
                return
            self._last_call = now
        self._held = None
        self._callback(*counts)

    def end(self) -> None:
        if self._held is not None:
            self._callback(*self._held)


def _embedded_counts(line: str) -> Optional[Tuple[int, int]]:
    """``done`` and ``pending`` when the line is an ``embedded`` event."""
    try:
        event = json.loads(line)
    except ValueError:
        return None
    if not isinstance(event, dict) or event.get("event") != "embedded":
        return None
    done, pending = event.get("done"), event.get("pending")
    if type(done) is not int or type(pending) is not int:  # a bool is an int to isinstance
        return None
    return done, pending


def search(
    binary: PathLike, db: PathLike, queries: Iterable[Mapping[str, Any]], *, model: Optional[PathLike] = None,
    run: Runner = run_command,
) -> List[Dict[str, Any]]:
    """Answer each of ``queries``: its ``id`` and its ``hits``, in the order given.

    Each query is one query line of the command. Any but a ``keyword`` query
    needs ``model``. With no query nothing is run.
    """
    ids = []
    lines = []
    for query in queries:  # here, as index reads its documents
        lines.append(json.dumps(query))
        ids.append(query.get("id"))
    if not lines:
        return []
    arguments = ["search", "--db", str(db)]
    if model is not None:
        arguments += ["--model", str(model)]
    results = _call(binary, arguments, lines, run)
    for result in results:
        if not _is_result(result):
            raise SearchFailed(f"semantic-search search printed a malformed result line: {json.dumps(result)[:80]}")
    if [result["id"] for result in results] != ids:
        raise SearchFailed("semantic-search search did not answer each query once, in order")
    return results


def status(
    binary: PathLike, db: PathLike, *, model: Optional[PathLike] = None, ids: bool = False,
    run: Runner = run_command,
) -> Dict[str, Any]:
    """What the database holds: the command's status object.

    With ``model`` the command also loads that model and counts the passages
    that wait for it. With ``ids`` the result has an ``ids`` list too, one
    object per held document.
    """
    arguments = ["status", "--db", str(db)]
    if model is not None:
        arguments += ["--model", str(model)]
    if ids:
        arguments.append("--ids")
    answers = _call(binary, arguments, [], run)
    if not answers or not _has_keys(answers[0], STATUS_KEYS):
        raise SearchFailed("semantic-search status did not print a status line")
    held = answers[1:]
    if not ids:
        if held:
            raise SearchFailed("semantic-search status printed more than its status line")
        return answers[0]
    for entry in held:
        if not _is_held_document(entry):
            raise SearchFailed(f"semantic-search status printed a malformed document line: {json.dumps(entry)[:80]}")
    return {**answers[0], "ids": held}


def _has_keys(answer: Any, keys: Iterable[str]) -> bool:
    return isinstance(answer, dict) and all(key in answer for key in keys)


def _is_result(answer: Any) -> bool:
    return (
        isinstance(answer, dict)
        and isinstance(answer.get("id"), str)
        and isinstance(answer.get("hits"), list)
        and all(_has_keys(hit, HIT_KEYS) for hit in answer["hits"])
    )


def _is_held_document(answer: Any) -> bool:
    return (
        isinstance(answer, dict)
        and isinstance(answer.get("id"), str)
        and isinstance(answer.get("title"), str)
        and isinstance(answer.get("entries"), list)
    )


def _call(
    binary: PathLike, arguments: Sequence[str], stdin_lines: Iterable[str], run: Runner,
    progress: Optional[_Progress] = None,
) -> List[Any]:
    """Run one operation; its stdout lines as parsed JSON."""
    # Absolute, because a bare name would be looked up on PATH.
    command = Path(binary).absolute()
    if not command.is_file():
        raise SearchUnavailable(f"there is no semantic-search command at {command}")
    on_stderr = progress.line if progress is not None else None
    returncode, stdout, stderr = run([str(command), *arguments], stdin_lines, on_stderr)
    if progress is not None:
        progress.end()
    if returncode != 0:
        failure = SearchUnavailable if returncode == EXIT_MODEL else SearchFailed
        raise failure(_failure_reason(returncode, stderr))
    return [_parse(line) for line in _lines(stdout)]


def _lines(text: str) -> List[str]:
    """The lines that hold something. ``splitlines`` would also split at
    characters a JSON string may hold, such as U+2028."""
    return [line for line in text.split("\n") if line.strip()]


def _parse(line: str) -> Any:
    try:
        return json.loads(line)
    except ValueError as err:
        raise SearchFailed(f"semantic-search printed a line that is not JSON: {line[:80]!r}") from err


def _failure_reason(returncode: int, stderr: str) -> str:
    """The last error event's reason; with none, the exit status and the last
    line that is no event, such as the system loader's."""
    reason = ""
    other = ""
    for line in _lines(stderr):
        try:
            event = json.loads(line)
        except ValueError:
            other = line
            continue
        if isinstance(event, dict) and event.get("event") == "error":
            reason = str(event.get("reason") or "")
    if reason:
        return reason
    return f"semantic-search exited {returncode}" + (f": {other}" if other else "")
