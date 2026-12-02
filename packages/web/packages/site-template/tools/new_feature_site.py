#!/usr/bin/env python3
"""Start a feature site: write a site repo's `site/` from the template's feature-site starter.

    python3 <toolkit>/packages/web/packages/site-template/tools/new_feature_site.py \\
        --site <repo> --id <id> --name <name> --domain <domain> --port <port> \\
        [--source site] [--force]
    python3 .../new_feature_site.py --render-to <dir> --id <id> --name <name> --domain <domain> --port <port>

A feature site is a fleet site that is not yet a product: the template's frame on `/`, the
family's legal pages, a hub-gated `/home`, the SSO callback and the header's satellite workspace
menu. `starters/feature-site/site/` is that `site/` folder with its five facts left as tokens:

    __SITE_ID__      the registry id, kebab case: the route group `(<id>)`, its sheet `<id>.css`,
                     the wrapper class `adh-<id>`, the app at `websites/sites/<id>`
    __SITE_PASCAL__  the id in PascalCase, for the group layout's component name
    __SITE_NAME__    the display name (used only by the placeholder content)
    __SITE_DOMAIN__  the production host, for `siteUrl`
    __SITE_PORT__    the dev server's port
    __SITE_REPO__    the path from the written folder back up to the repo root (`..` for `site/`,
                     `../..` for `--source sites/demo`), for site.json's `$schema`

Text files are written with the tokens substituted, in their paths too; any other file (the
placeholder art) is copied as it is. The starter holds no words: every word a page shows is
content-buildr's, read from the app's `src/content/` and `src/landing.json`.

A site with no adhcontent folder yet has none of those, and the Next build needs them, so the
starter's `content/` is a placeholder for each, derived from the name alone. Each is written into
the app (`websites/sites/<id>/`) only where that file is absent: content-buildr owns those paths,
and its output is never overwritten. The placeholders say so in their `$generated` banner, and
content-buildr's first `content.py update` replaces them.

The script writes `site/` once. After that the site owns it and grows it; the assembler
(`assemble_site.py`) writes the app from it. `--force` replaces an existing `site/` outright,
but only one this script wrote: a folder whose root `site.json` is the starter's (the
site-template `$schema`, an `output` under `websites/sites/`) and with no git checkout inside.
`--render-to` writes only the rendered `site/` tree into a directory and touches no repo, for
comparing a site's `site/` with what the starter renders for it.

Prints one JSON object on stdout: what it wrote and what is left for the site's owner.
Exit 0: written. Exit 2: invalid input, one problem per line on stderr, each prefixed
`new-feature-site: `. Stdlib only.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import sys
from pathlib import Path

# The assembler's own path guards, so `--source` is held to the rule `site.json`'s `source` is.
from assemble_site import inside, safe_rel

PACKAGE = Path(__file__).resolve().parent.parent
STARTER = PACKAGE / "starters" / "feature-site"
STARTER_SITE = STARTER / "site"
STARTER_CONTENT = STARTER / "content"

SOURCE = "site"
# Where the app lands, under the site repo; the starter's site.json names the same path.
APP_PARENT = "websites/sites"

ID_PATTERN = re.compile(r"[a-z][a-z0-9-]*")
DOMAIN_PATTERN = re.compile(r"(?=.{1,253}\Z)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]")
TOKEN = re.compile(r"__SITE_[A-Z]+__")

IGNORED_NAMES = {".DS_Store", "__pycache__"}
# The starter's site.json names its schema by this tail, whatever `__SITE_REPO__` became.
STARTER_SCHEMA_TAIL = "/site-template/schema/site.schema.json"


class InvalidInput(Exception):
    """One or more problems with the arguments; each is one line on stderr."""

    def __init__(self, problems: list[str]):
        super().__init__("\n".join(problems))
        self.problems = problems


def pascal_case(site_id: str) -> str:
    """`my-site` -> `MySite`, `myagenticdevteam` -> `Myagenticdevteam`."""
    return "".join(part[:1].upper() + part[1:] for part in site_id.split("-") if part)


def site_tokens(site_id: str, name: str, domain: str, port: int, source: str = SOURCE) -> dict[str, str]:
    """`source` is the folder written, relative to the repo; it sets how far `__SITE_REPO__` climbs."""
    return {
        "__SITE_ID__": site_id,
        "__SITE_PASCAL__": pascal_case(site_id),
        "__SITE_NAME__": name,
        "__SITE_DOMAIN__": domain,
        "__SITE_PORT__": str(port),
        "__SITE_REPO__": "/".join([".."] * len(source.split("/"))),
    }


def check_inputs(site_id: str, name: str, domain: str, port: int) -> None:
    problems = []
    if not ID_PATTERN.fullmatch(site_id) or site_id.endswith("-") or "--" in site_id:
        problems.append(f"--id {site_id!r} is not a kebab-case id (^[a-z][a-z0-9-]*$, no empty segment)")
    if not name.strip() or any(c in name for c in "\r\n"):
        problems.append("--name must be one non-empty line")
    if not DOMAIN_PATTERN.fullmatch(domain):
        problems.append(f"--domain {domain!r} is not a lowercase host name (e.g. example.com)")
    if not 1024 <= port <= 65535:
        problems.append(f"--port {port} is not between 1024 and 65535")
    if problems:
        raise InvalidInput(problems)


def substitute(text: str, values: dict[str, str], *, json_file: bool) -> str:
    """Every token replaced in one pass, so token text inside a value (a name that reads
    `__SITE_DOMAIN__`) is written as it is, never substituted again. In a JSON file the value is
    escaped as a JSON string's body. The caller has already refused unknown tokens."""
    def value(match: re.Match[str]) -> str:
        raw = values[match.group(0)]
        return json.dumps(raw, ensure_ascii=False)[1:-1] if json_file else raw
    return TOKEN.sub(value, text)


def unknown_token(text: str, values: dict[str, str]) -> str | None:
    """The first token in the starter's own text that this script has no value for."""
    return next((t for t in TOKEN.findall(text) if t not in values), None)


def starter_files(root: Path) -> list[Path]:
    return sorted(
        p for p in root.rglob("*")
        if p.is_file() and not any(part in IGNORED_NAMES for part in p.relative_to(root).parts)
    )


def render_starter(root: Path, values: dict[str, str]) -> dict[str, bytes]:
    """The starter tree at `root`, rendered: relative path -> bytes."""
    out: dict[str, bytes] = {}
    for path in starter_files(root):
        starter_rel = path.relative_to(root).as_posix()
        data = path.read_bytes()
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            text = None
        # Checked on the starter, never on the result, which holds the caller's values.
        left = unknown_token(starter_rel, values) or (unknown_token(text, values) if text is not None else None)
        if left:
            # The starter's bug, not the caller's: a token this script does not know.
            raise RuntimeError(f"{starter_rel}: unknown token {left}")
        rel = substitute(starter_rel, values, json_file=False)
        if text is None:
            out[rel] = data
            continue
        out[rel] = substitute(text, values, json_file=path.suffix == ".json").encode("utf-8")
    return out


def write_files(dest: Path, files: dict[str, bytes]) -> list[str]:
    for rel, data in files.items():
        target = dest / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    return sorted(files)


def is_nonempty_dir(path: Path) -> bool:
    """A folder holding anything but Finder and Python litter (`IGNORED_NAMES`)."""
    return path.is_dir() and any(entry.name not in IGNORED_NAMES for entry in path.iterdir())


def written_by_starter(site_json: Path) -> bool:
    """The starter's own site.json: an object whose `$schema` is the site-template schema and whose
    `output` is under `websites/sites/`. content-buildr's copy (`src/content/site/site.json`) and any
    other site.json carry neither, so a folder holding one of those is never taken for this script's."""
    try:
        data = json.loads(site_json.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, ValueError):
        return False
    if not isinstance(data, dict):
        return False
    schema, output = data.get("$schema"), data.get("output")
    return (isinstance(schema, str) and schema.endswith(STARTER_SCHEMA_TAIL)
            and isinstance(output, str) and output.startswith(f"{APP_PARENT}/"))


def holds_git_checkout(path: Path, label: str) -> bool:
    """Whether a `.git` sits anywhere under `path`, stopping at the first. A folder the walk cannot
    read is refused rather than skipped: a `.git` could be in it, and rmtree would fail there halfway.
    Symlinked folders are not followed; rmtree removes the link, never what it points at."""
    def unreadable(error: OSError) -> None:
        raise InvalidInput([f"{label}: cannot read {error.filename} ({error.strerror}), so --force cannot "
                            "check it holds no git checkout. Remove it yourself if you mean to"])
    for _, dirs, files in os.walk(path, onerror=unreadable):
        if ".git" in dirs or ".git" in files:
            return True
    return False


def clear_for_force(path: Path, label: str) -> None:
    """`--force` deletes only what this script wrote before: a folder holding the starter's
    `site.json` at its root (site-template `$schema`, `output` under websites/sites/) and no git
    checkout anywhere inside it. `--source websites` or
    `--render-to ~` is refused, never deleted. A missing or empty folder has nothing to replace.
    A symlink is refused too: what it points at was never this script's to replace."""
    if path.is_symlink():
        raise InvalidInput([f"{label} is a symlink; --force never replaces what a link points at. "
                            "Remove it yourself if you mean to"])
    if not is_nonempty_dir(path):
        return
    if not (path / "site.json").is_file():
        raise InvalidInput([f"{label} has no site.json at its root, so it is not a site/ folder this "
                            "script wrote; --force replaces only that. Remove it yourself if you mean to"])
    if not written_by_starter(path / "site.json"):
        raise InvalidInput([f"{label} holds a site.json this script did not write (no site-template "
                            f"$schema, or an output outside {APP_PARENT}/); --force replaces only its own. "
                            "Remove it yourself if you mean to"])
    if holds_git_checkout(path, label):
        raise InvalidInput([f"{label} holds a git checkout; --force never deletes one. "
                            "Remove it yourself if you mean to"])
    shutil.rmtree(path)


def owner_steps(site_id: str, name: str, domain: str, port: int, source: str) -> list[str]:
    """What the script leaves for the site's owner: every step touches shared ground."""
    source_arg = "" if source == SOURCE else f" --source {source}"
    return [
        "Assemble the app: python3 websites/external/adhsdk/packages/web/packages/site-template/"
        f"tools/assemble_site.py --site .{source_arg}",
        f"Add the site's words in adhcontent: content/{site_id}website/ (content-buildr.json, "
        f"landing/sites/{site_id}.md, site/site.md, site/home.md), link this repo as "
        f".site-repos/{site_id}website and run `python3 tools/content.py update {site_id}website` "
        "there; it replaces the placeholder content.",
        f"Register the site in @adh-sdk/adh-registry: the SiteId union and SITES entry for "
        f"'{site_id}' ({name}, https://{domain}), MAIN_SITE_IDS, SITE_CATEGORIES, its story, its "
        "fleetMenuGroups row and its menu-icons entry. defineSite's id is typed by SiteId, so the "
        "app does not typecheck until this lands.",
        f"Add the site to the fleet roster (adh-tools) with port {port}.",
        f"Wire the repo's deploy and local runs: websites/pnpm-workspace.yaml naming sites/{site_id}, "
        f".shipr, .sites/suite.toml (port {port}) and a Vercel project whose Root Directory is "
        f"{APP_PARENT}/{site_id}.",
        "Replace the placeholder art (site/public/site/og.png and glyph.svg, the icons in "
        "site/app-routes/) when the site has its own.",
    ]


def start_site(args: argparse.Namespace) -> dict:
    check_inputs(args.id, args.name, args.domain, args.port)
    rel = safe_rel(args.source)
    if rel is None:
        raise InvalidInput([f"--source {args.source!r} is not a plain relative path inside --site "
                            "(no `.`, `..`, empty segment or leading `/`)"])
    values = site_tokens(args.id, args.name, args.domain, args.port, rel)
    site_files = render_starter(STARTER_SITE, values)

    if args.render_to:
        dest = Path(args.render_to).resolve()
        if dest.exists() and not dest.is_dir():
            raise InvalidInput([f"--render-to {dest} exists and is not a directory"])
        if is_nonempty_dir(dest) and not args.force:
            raise InvalidInput([f"--render-to {dest} exists and is not empty (pass --force to replace it)"])
        if args.force:
            clear_for_force(dest, f"--render-to {dest}")
        return {"renderedTo": str(dest), "wrote": write_files(dest, site_files)}

    repo = Path(args.site).resolve()
    if not repo.is_dir():
        raise InvalidInput([f"--site {repo} is not a directory"])
    if not inside(repo, rel):
        raise InvalidInput([f"--source {args.source!r} leads outside --site {repo} (through a symlink)"])
    source = repo / rel
    if source.exists() and not source.is_dir():
        raise InvalidInput([f"{args.source} exists in {repo} and is not a directory"])
    if is_nonempty_dir(source) and not args.force:
        raise InvalidInput([f"{args.source}/ already exists in {repo} and is not empty (pass --force to replace it)"])
    if args.force:
        clear_for_force(source, f"{args.source}/ in {repo}")
    wrote = write_files(source, site_files)

    # The placeholder content: only where content-buildr has written nothing yet.
    app = repo / APP_PARENT / args.id
    content_wrote: list[str] = []
    content_kept: list[str] = []
    for rel, data in render_starter(STARTER_CONTENT, values).items():
        target = app / rel
        if target.exists():
            content_kept.append(rel)
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        content_wrote.append(rel)

    return {
        "site": str(repo),
        "source": args.source,
        "id": args.id,
        "app": f"{APP_PARENT}/{args.id}",
        "wrote": [f"{args.source}/{rel}" for rel in wrote],
        "content": {
            "wrote": [f"{APP_PARENT}/{args.id}/{rel}" for rel in sorted(content_wrote)],
            "kept": [f"{APP_PARENT}/{args.id}/{rel}" for rel in sorted(content_kept)],
        },
        "next": owner_steps(args.id, args.name, args.domain, args.port, args.source),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Write a feature site's site/ from the site template's starter.")
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--site", help="the site repo whose site/ to write")
    target.add_argument("--render-to", help="render only the site/ tree into this directory")
    parser.add_argument("--id", required=True, help="the registry id, kebab case")
    parser.add_argument("--name", required=True, help="the display name")
    parser.add_argument("--domain", required=True, help="the production host, e.g. example.com")
    parser.add_argument("--port", required=True, type=int, help="the dev server's port")
    parser.add_argument("--source", default=SOURCE, help="the folder under --site to write (default: site)")
    parser.add_argument("--force", action="store_true", help="replace an existing target this script wrote (the starter's site.json at its root)")
    try:
        args = parser.parse_args(argv)
    except SystemExit as exit_:
        return 2 if exit_.code else 0
    try:
        result = start_site(args)
    except InvalidInput as error:
        for problem in error.problems:
            print(f"new-feature-site: {problem}", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
