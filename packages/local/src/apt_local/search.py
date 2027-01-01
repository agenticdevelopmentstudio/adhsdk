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
from pathlib import Path
from typing import Any, Callable, Dict, Iterable, List, Optional, Sequence, Tuple, Union

PathLike = Union[str, Path]
OnStderr = Optional[Callable[[str], None]]
# (command and arguments, stdin's lines, called with each stderr line) -> (exit status, stdout, stderr)
Runner = Callable[[Sequence[str], Iterable[str], OnStderr], Tuple[int, str, str]]

# The command's exit status when its embedding model cannot be loaded or used.
EXIT_MODEL = 3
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
    if not answers or not _is_status(answers[0]):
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


def _is_status(answer: Any) -> bool:
    return isinstance(answer, dict) and all(key in answer for key in STATUS_KEYS)


def _is_held_document(answer: Any) -> bool:
    return (
        isinstance(answer, dict)
        and isinstance(answer.get("id"), str)
        and isinstance(answer.get("title"), str)
        and isinstance(answer.get("entries"), list)
    )


def _call(
    binary: PathLike, arguments: Sequence[str], stdin_lines: Iterable[str], run: Runner, on_stderr: OnStderr = None
) -> List[Any]:
    """Run one operation; its stdout lines as parsed JSON."""
    # Absolute, because a bare name would be looked up on PATH.
    command = Path(binary).absolute()
    if not command.is_file():
        raise SearchUnavailable(f"there is no semantic-search command at {command}")
    returncode, stdout, stderr = run([str(command), *arguments], stdin_lines, on_stderr)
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
