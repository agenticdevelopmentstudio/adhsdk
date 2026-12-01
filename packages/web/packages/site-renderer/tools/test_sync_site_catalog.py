"""Tests for sync_site_catalog.py, with `git` and `tsx` faked through `subprocess.run`.

    python3 -m unittest tools/test_sync_site_catalog.py
"""

from __future__ import annotations

import contextlib
import io
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import sync_site_catalog as sync  # noqa: E402

# The last commit at the ref that changed safety.ts, which the header names, and the ref's own
# tip, which it must not: they differ, so a test can tell which one the header holds.
COMMIT = "0123456789abcdef0123456789abcdef01234567"
TIP = "fedcba9876543210fedcba9876543210fedcba98"
SAFETY_SOURCE = "export const SITE_FILE_PATH_PREFIX = '/files/';\n"
CATALOG_OUTPUT = '{\n  "schemaVersion": 1\n}'


def fake_run(cmd, cwd=None, capture_output=False, text=False, git=None):
    """Answer the tool's `git rev-parse`, `git log`, `git show` and `tsx` calls.

    `git` holds the answers that move: `tip` for `rev-parse`, `safety` for `log` (the last commit
    to change safety.ts; empty when none did).
    """
    git = git if git is not None else {"tip": TIP, "safety": COMMIT}
    if cmd[0] == "git" and "rev-parse" in cmd:
        out = git["tip"] + "\n"
    elif cmd[0] == "git" and "log" in cmd:
        out = git["safety"] + "\n" if git["safety"] else ""
    elif cmd[0] == "git" and "show" in cmd:
        spec = cmd[-1]
        out = SAFETY_SOURCE if spec.endswith("/safety.ts") else "// " + spec + "\n"
    elif cmd[0].endswith("tsx"):
        out = CATALOG_OUTPUT
    else:
        raise AssertionError(f"unexpected command: {cmd}")
    return subprocess.CompletedProcess(cmd, 0, stdout=out, stderr="")


class FakeBackend(unittest.TestCase):
    """A temp checkout holding `node_modules/.bin/tsx`, and temp output paths."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.checkout = root / "adhbackend"
        tsx = self.checkout / sync.TSX
        tsx.parent.mkdir(parents=True)
        tsx.write_text("", encoding="utf-8")
        self.package = root / "site-renderer"
        self.json_path = self.package / "src" / "catalog" / "site-catalog.json"
        self.safety_path = self.package / "src" / "catalog" / "safety.ts"
        for target, value in (
            ("PACKAGE_ROOT", self.package),
            ("CATALOG_JSON", self.json_path),
            ("SAFETY_TS", self.safety_path),
        ):
            patcher = mock.patch.object(sync, target, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.git = {"tip": TIP, "safety": COMMIT}
        run_patcher = mock.patch.object(
            sync.subprocess, "run", side_effect=lambda cmd, **kw: fake_run(cmd, git=self.git, **kw)
        )
        self.run_mock = run_patcher.start()
        self.addCleanup(run_patcher.stop)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def main(self, *args: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = sync.main(list(args))
        return code, out.getvalue(), err.getvalue()


class ArgumentTests(unittest.TestCase):
    def test_checkout_is_required(self) -> None:
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as raised:
            sync.parse_args([])
        self.assertEqual(raised.exception.code, 2)

    def test_ref_defaults_to_origin_main(self) -> None:
        args = sync.parse_args(["/some/checkout"])
        self.assertEqual(args.ref, "origin/main")
        self.assertFalse(args.check)

    def test_empty_ref_is_refused(self) -> None:
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as raised:
            sync.parse_args(["/some/checkout", "--ref", " "])
        self.assertEqual(raised.exception.code, 2)

    def test_missing_checkout_exits_2(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = sync.main(["/no/such/checkout/anywhere"])
        self.assertEqual(code, 2)
        self.assertIn("not a directory", err.getvalue())


class HeaderTests(unittest.TestCase):
    def test_header_names_source_ref_and_commit(self) -> None:
        header = sync.safety_header("origin/main", COMMIT)
        self.assertIn("src/adh/src/lib/sites/document/safety.ts", header)
        self.assertIn("`origin/main`", header)
        self.assertIn(COMMIT, header)
        self.assertIn("never edit it by hand", header)
        self.assertTrue(header.startswith("/**\n"))
        self.assertTrue(header.endswith(" */\n"))


class SyncTests(FakeBackend):
    def test_writes_both_files(self) -> None:
        code, out, _ = self.main(str(self.checkout))
        self.assertEqual(code, 0)
        self.assertEqual(self.json_path.read_text(encoding="utf-8"), CATALOG_OUTPUT + "\n")
        safety = self.safety_path.read_text(encoding="utf-8")
        self.assertTrue(safety.startswith(sync.safety_header("origin/main", COMMIT)))
        self.assertTrue(safety.endswith(SAFETY_SOURCE))
        self.assertIn("wrote:", out)

    def test_reads_every_source_at_the_ref(self) -> None:
        self.main(str(self.checkout), "--ref", "abc123")
        shown = [c.args[0][-1] for c in self.run_mock.call_args_list if "show" in c.args[0]]
        self.assertEqual(
            sorted(shown), sorted(f"abc123:{sync.DOCUMENT_DIR}/{n}" for n in sync.SOURCE_FILES)
        )

    def test_check_reports_a_changed_file_and_writes_nothing(self) -> None:
        self.main(str(self.checkout))
        self.json_path.write_text("{}\n", encoding="utf-8")
        code, out, _ = self.main(str(self.checkout), "--check")
        self.assertEqual(code, 1)
        self.assertIn("would change: src/catalog/site-catalog.json", out)
        self.assertNotIn("safety.ts", out)
        self.assertEqual(self.json_path.read_text(encoding="utf-8"), "{}\n")

    def test_check_passes_when_up_to_date(self) -> None:
        self.main(str(self.checkout))
        code, out, _ = self.main(str(self.checkout), "--check")
        self.assertEqual(code, 0)
        self.assertEqual(out, "")

    def test_check_reports_missing_files(self) -> None:
        code, out, _ = self.main(str(self.checkout), "--check")
        self.assertEqual(code, 1)
        self.assertIn("would change: src/catalog/site-catalog.json", out)
        self.assertIn("would change: src/catalog/safety.ts", out)
        self.assertFalse(self.json_path.exists())

    def test_failed_command_exits_2(self) -> None:
        self.run_mock.side_effect = lambda cmd, **_: subprocess.CompletedProcess(
            cmd, 128, stdout="", stderr="fatal: bad ref"
        )
        code, _, err = self.main(str(self.checkout))
        self.assertEqual(code, 2)
        self.assertIn("fatal: bad ref", err)


class SafetyStampTests(FakeBackend):
    """The safety.ts header names the last commit at the ref that changed safety.ts."""

    def git_calls(self, verb: str) -> list[list[str]]:
        return [c.args[0] for c in self.run_mock.call_args_list if c.args[0][0] == "git" and verb in c.args[0]]

    def test_header_names_the_last_commit_to_change_safety_not_the_tip(self) -> None:
        self.main(str(self.checkout))
        header = self.safety_path.read_text(encoding="utf-8").split(" */\n", 1)[0]
        self.assertIn(f"`origin/main`, last changed in {COMMIT}.", header)
        self.assertNotIn(TIP, header)

    def test_asks_git_log_for_safety_ts_at_the_ref(self) -> None:
        self.main(str(self.checkout), "--ref", "abc123")
        logs = self.git_calls("log")
        self.assertEqual(len(logs), 1)
        log = logs[0]
        self.assertIn("-1", log)
        self.assertIn("--format=%H", log)
        # The ref, then the path after `--`, so the history is limited to that one file.
        self.assertEqual(log[log.index("--") - 1 :], ["abc123", "--", f"{sync.DOCUMENT_DIR}/safety.ts"])

    def test_still_verifies_the_ref_first(self) -> None:
        self.main(str(self.checkout), "--ref", "abc123")
        self.assertEqual(len(self.git_calls("rev-parse")), 1)
        self.assertIn("abc123^{commit}", self.git_calls("rev-parse")[0])

    def test_a_bad_ref_fails_before_the_log_is_read(self) -> None:
        def refuse_rev_parse(cmd, **kw):
            if cmd[0] == "git" and "rev-parse" in cmd:
                return subprocess.CompletedProcess(cmd, 128, stdout="", stderr="fatal: bad ref")
            return fake_run(cmd, git=self.git, **kw)

        self.run_mock.side_effect = refuse_rev_parse
        code, _, err = self.main(str(self.checkout), "--ref", "nope")
        self.assertEqual(code, 2)
        self.assertIn("fatal: bad ref", err)
        self.assertEqual(self.git_calls("log"), [])

    def test_check_passes_when_the_tip_moves_but_safety_did_not(self) -> None:
        self.main(str(self.checkout))
        self.git["tip"] = "1111111111111111111111111111111111111111"
        code, out, _ = self.main(str(self.checkout), "--check")
        self.assertEqual(code, 0)
        self.assertEqual(out, "")

    def test_check_reports_safety_when_a_newer_commit_changed_it(self) -> None:
        self.main(str(self.checkout))
        self.git["safety"] = "2222222222222222222222222222222222222222"
        code, out, _ = self.main(str(self.checkout), "--check")
        self.assertEqual(code, 1)
        self.assertIn("would change: src/catalog/safety.ts", out)
        self.assertNotIn("site-catalog.json", out)

    def test_no_commit_touching_safety_exits_2(self) -> None:
        self.git["safety"] = ""
        code, _, err = self.main(str(self.checkout))
        self.assertEqual(code, 2)
        self.assertIn(f"no commit at origin/main touches {sync.DOCUMENT_DIR}/safety.ts", err)
        self.assertFalse(self.safety_path.exists())


if __name__ == "__main__":
    unittest.main()
