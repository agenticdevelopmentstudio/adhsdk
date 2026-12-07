#!/usr/bin/env python3
"""clean_dist empties dist of everything but stylesheets, and prunes the directories it empties."""
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "clean_dist.py"


def run(cwd: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args], cwd=cwd, capture_output=True, text=True
    )


def test_keeps_css_and_removes_the_rest() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        pkg = Path(tmp)
        dist = pkg / "dist"
        (dist / "css").mkdir(parents=True)
        (dist / "chunks").mkdir()
        (dist / "css" / "frame.css").write_text("a{}", encoding="utf-8")
        (dist / "index.js").write_text("x", encoding="utf-8")
        (dist / "index.js.map").write_text("x", encoding="utf-8")
        (dist / "index.d.ts").write_text("x", encoding="utf-8")
        (dist / "chunks" / "chunk-ABC.js").write_text("x", encoding="utf-8")

        result = run(pkg)
        assert result.returncode == 0, result.stdout + result.stderr
        assert (dist / "css" / "frame.css").read_text(encoding="utf-8") == "a{}"
        left = sorted(p.relative_to(dist).as_posix() for p in dist.rglob("*"))
        assert left == ["css", "css/frame.css"], left


def test_missing_dist_is_already_clean() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        result = run(Path(tmp))
        assert result.returncode == 0, result.stdout + result.stderr


def test_explicit_dist_argument() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        pkg = Path(tmp)
        (pkg / "out").mkdir()
        (pkg / "out" / "a.js").write_text("x", encoding="utf-8")
        result = run(pkg, "out")
        assert result.returncode == 0, result.stdout + result.stderr
        assert not (pkg / "out" / "a.js").exists()


if __name__ == "__main__":
    test_keeps_css_and_removes_the_rest()
    test_missing_dist_is_already_clean()
    test_explicit_dist_argument()
    print("clean_dist_test: 3 passed")
