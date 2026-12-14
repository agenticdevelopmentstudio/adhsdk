#!/usr/bin/env python3
"""Write the starter page: one freshly added element of every site catalog kind, as the adhsdk builds it.

The page is `starterSitePage()` from `src/site-document-edit.ts`, which adds each kind of the
catalog snapshot once with the real `addSiteElement`. This tool runs `tools/print-starter-page.ts`
with the package's own `tsx` (with `--conditions=development`, so the workspace packages are read
from source) and writes what it prints to `src/__fixtures__/starter-page.json`.

That file is the one page both sides test: `site-element-starters.test.ts` holds it equal to what
the code builds, and adhbackend keeps a byte-for-byte copy at
`src/adh/test/fixtures/site-starter-page/starter-page.json` that its validator must accept.

    python3 tools/build_starter_page.py [--check]

`--check` writes nothing and exits 1 when the file differs from what the code builds. Stdlib only.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

PACKAGE_ROOT = Path(__file__).resolve().parent.parent
TSX = PACKAGE_ROOT / "node_modules" / ".bin" / "tsx"
ENTRY = PACKAGE_ROOT / "tools" / "print-starter-page.ts"
OUTPUT = PACKAGE_ROOT / "src" / "__fixtures__" / "starter-page.json"


def build() -> str:
    """The starter page's JSON, as the code builds it now."""
    if not TSX.exists():
        sys.exit(f"error: {TSX} is missing; run `pnpm install` in packages/web first")
    result = subprocess.run(
        [str(TSX), "--conditions=development", str(ENTRY)],
        cwd=PACKAGE_ROOT,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        sys.exit(f"error: {ENTRY.name} failed:\n{result.stderr}")
    return result.stdout


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="write nothing; exit 1 if the file is stale")
    args = parser.parse_args(argv)

    built = build()
    current = OUTPUT.read_text(encoding="utf-8") if OUTPUT.exists() else None
    if args.check:
        if current != built:
            print(f"stale: {OUTPUT.relative_to(PACKAGE_ROOT)}")
            return 1
        print(f"up to date: {OUTPUT.relative_to(PACKAGE_ROOT)}")
        return 0
    if current == built:
        print(f"unchanged: {OUTPUT.relative_to(PACKAGE_ROOT)}")
        return 0
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(built, encoding="utf-8")
    print(f"wrote: {OUTPUT.relative_to(PACKAGE_ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
