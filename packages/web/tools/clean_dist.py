#!/usr/bin/env python3
"""Empty a package's dist/ once, before tsup runs, keeping its stylesheets.

Run from a package root: `python3 ../../tools/clean_dist.py && tsup && ...`.

Why this exists rather than tsup's own `clean`: a tsup.config.ts that exports an ARRAY of
configs gets them built concurrently (tsup's `build()` maps the array through one
`Promise.all`), and each config's `clean` is a glob of `dist/**/*` followed by an unlink of
every path the glob returned. A sibling config that writes its entry while that glob is in
flight has its path in the list (the previous build left the same filename there), so the
fresh file is deleted and the build still exits 0. Seen as `dist/frame-inline-scripts.js`
missing after `pnpm build:shared`. Emptying dist here, once, before any config starts, leaves
nothing concurrent to race, so every config in an array says `clean: false`.

Stylesheets are kept, for the reason landing's tsup.config.ts gives: `build:css` writes them
a step after tsup, so deleting them leaves a window in which the package's `./css/*` exports
point at nothing. copy-css.mjs mirrors src to dist and prunes the orphans, so keeping them
costs nothing in staleness. Directories left empty are removed.
"""
from __future__ import annotations

import sys
from pathlib import Path

KEEP_SUFFIX = ".css"


def clean_dist(dist: Path) -> int:
    """Delete every non-stylesheet file under `dist`, then the directories left empty.

    Returns how many files were deleted. A missing dist is already clean."""
    if not dist.exists():
        return 0
    if not dist.is_dir():
        raise NotADirectoryError(f"{dist} is not a directory")
    removed = 0
    for path in sorted(dist.rglob("*"), reverse=True):
        if path.is_symlink() or path.is_file():
            if path.suffix != KEEP_SUFFIX:
                path.unlink()
                removed += 1
        elif path.is_dir() and not any(path.iterdir()):
            path.rmdir()
    return removed


def main(argv: list[str]) -> int:
    if len(argv) > 2:
        print("usage: clean_dist.py [DIST]  (default: dist)", file=sys.stderr)
        return 2
    dist = Path(argv[1] if len(argv) == 2 else "dist")
    clean_dist(dist)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
