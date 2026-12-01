#!/usr/bin/env python3
"""Sync the site catalog snapshot from the adhbackend source.

The site catalog is defined once, in adhbackend's `src/adh/src/lib/sites/document/`. This tool
reads those files at a git ref (so the checkout is never switched), runs the backend's own
`siteCatalog()` with the checkout's `tsx`, and writes two tracked files:

- `src/catalog/site-catalog.json`: `JSON.stringify(siteCatalog(), null, 2)`, byte for byte.
- `src/catalog/safety.ts`: the backend's `safety.ts` verbatim, under a header naming its source.

    python3 tools/sync_site_catalog.py <adhbackend checkout> [--ref origin/main] [--check]

The checkout is a required argument; no path is derived. `--check` writes nothing, and exits 1
naming each file that would change. Stdlib only.
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

DOCUMENT_DIR = "src/adh/src/lib/sites/document"
SOURCE_FILES = (
    "catalog.ts",
    "elements.ts",
    "jsonSchema.ts",
    "props.ts",
    "safety.ts",
    "templates.ts",
    "validate.ts",
)
NODE_MODULES = "src/adh/node_modules"
TSX = "src/adh/node_modules/.bin/tsx"

PACKAGE_ROOT = Path(__file__).resolve().parent.parent
CATALOG_JSON = PACKAGE_ROOT / "src" / "catalog" / "site-catalog.json"
SAFETY_TS = PACKAGE_ROOT / "src" / "catalog" / "safety.ts"

PRINT_SCRIPT = (
    "import { siteCatalog } from './catalog.ts';\n"
    "process.stdout.write(JSON.stringify(siteCatalog(), null, 2));\n"
)


class SyncError(Exception):
    """A failure the tool reports and exits 2 on."""


def run(cmd: list[str], cwd: Path | None = None) -> str:
    result = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    if result.returncode != 0:
        raise SyncError(f"{' '.join(cmd)} failed ({result.returncode}): {result.stderr.strip()}")
    return result.stdout


def check_checkout(checkout: Path) -> None:
    if not checkout.is_dir():
        raise SyncError(f"not a directory: {checkout}")
    if not (checkout / TSX).exists():
        raise SyncError(f"no tsx at {checkout / TSX}; install the backend's dependencies first")


def resolve_commit(checkout: Path, ref: str) -> str:
    """The last commit at `ref` that changed `safety.ts`.

    Not `ref`'s own tip: that moves with every backend commit, so `--check` would report drift
    whenever adhbackend's main advanced, even with the snapshot's sources unchanged.
    """
    run(["git", "-C", str(checkout), "rev-parse", "--verify", f"{ref}^{{commit}}"])
    commit = run(
        ["git", "-C", str(checkout), "log", "-1", "--format=%H", ref, "--", f"{DOCUMENT_DIR}/safety.ts"]
    ).strip()
    if not commit:
        raise SyncError(f"no commit at {ref} touches {DOCUMENT_DIR}/safety.ts")
    return commit


def show(checkout: Path, ref: str, path: str) -> str:
    return run(["git", "-C", str(checkout), "show", f"{ref}:{path}"])


def safety_header(ref: str, commit: str) -> str:
    return (
        "/**\n"
        f" * Synced from adhbackend `{DOCUMENT_DIR}/safety.ts` at `{ref}`, last changed in {commit}.\n"
        " * Written by `tools/sync_site_catalog.py`; never edit it by hand. Re-run the tool to update.\n"
        " */\n"
    )


def build_outputs(checkout: Path, ref: str) -> dict[Path, str]:
    """The content each tracked file should hold, read from the backend at `ref`."""
    check_checkout(checkout)
    commit = resolve_commit(checkout, ref)
    sources = {name: show(checkout, ref, f"{DOCUMENT_DIR}/{name}") for name in SOURCE_FILES}
    with tempfile.TemporaryDirectory(prefix="site-catalog-") as tmp:
        work = Path(tmp)
        for name, text in sources.items():
            (work / name).write_text(text, encoding="utf-8")
        os.symlink(checkout / NODE_MODULES, work / "node_modules", target_is_directory=True)
        script = work / "print-catalog.ts"
        script.write_text(PRINT_SCRIPT, encoding="utf-8")
        catalog = run([str(checkout / TSX), str(script)], cwd=work)
    if not catalog.strip():
        raise SyncError("tsx printed no catalog")
    return {
        CATALOG_JSON: catalog.rstrip("\n") + "\n",
        SAFETY_TS: safety_header(ref, commit) + sources["safety.ts"],
    }


def changed_files(outputs: dict[Path, str]) -> list[Path]:
    changed = []
    for path, text in outputs.items():
        current = path.read_text(encoding="utf-8") if path.exists() else None
        if current != text:
            changed.append(path)
    return changed


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("checkout", help="the adhbackend checkout to read (it is only read)")
    parser.add_argument("--ref", default="origin/main", help="the git ref to read (default origin/main)")
    parser.add_argument("--check", action="store_true", help="write nothing; exit 1 if a file would change")
    args = parser.parse_args(argv)
    if not args.ref.strip():
        parser.error("--ref must not be empty")
    return args


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    checkout = Path(args.checkout).expanduser().resolve()
    try:
        outputs = build_outputs(checkout, args.ref)
    except SyncError as error:
        print(f"sync_site_catalog: {error}", file=sys.stderr)
        return 2
    changed = changed_files(outputs)
    if args.check:
        for path in changed:
            print(f"would change: {path.relative_to(PACKAGE_ROOT)}")
        return 1 if changed else 0
    for path in changed:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(outputs[path], encoding="utf-8")
        print(f"wrote: {path.relative_to(PACKAGE_ROOT)}")
    if not changed:
        print("up to date")
    return 0


if __name__ == "__main__":
    sys.exit(main())
