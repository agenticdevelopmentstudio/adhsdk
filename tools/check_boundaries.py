#!/usr/bin/env python3
"""Toolkit boundary guard: toolkit packages are shared BETWEEN repos, so a
portable package may not import the adh VOCABULARY tier, and no package source
may import a consumer app's aliases (`@/...`).

## The rule

Two tiers, one direction:

  * MECHANISM — every package whose npm name is `@adh-sdk/<x>` for some
    `<x>` that is not `adh`/`adh-*`. Portable verbatim to another product.
  * VOCABULARY — `@adh-sdk/adh` and its `@adh-sdk/adh-*`
    siblings: adh's site registry, concept taxonomy, brand and legal copy.

Vocabulary may import mechanism. Mechanism may NEVER import vocabulary — that
import resolves fine inside adh's workspace and fails, or silently ships adh's
vocabulary, in any other consumer.

## Why the banned set is DISCOVERED, not listed

The predecessors of this guard hardcoded `@adh-shared/` and `@adh/`. Both
namespaces were folded into `@adh-sdk/adh*` on 2026-07-30, three days
after the guards were written. From that moment the guards walked the whole
tree, matched nothing that could exist, and printed "clean" unconditionally —
for months, while the drift they existed to catch accumulated. A guard that
cannot fail is worse than no guard, because it reads as coverage.

So the banned set is derived from the tree: any package whose `package.json`
name starts with `@adh-sdk/adh` IS the vocabulary tier, and is thereby
also what mechanism packages may not import. Add `adh-foo` tomorrow and it is
banned the same day, with no edit here. `check_boundaries_test.py` plants a
violation and asserts this script reports it — the property that a "clean"
result is meaningful.

(When the tiered directory layout lands, `_is_vocabulary` becomes "lives under
the vocabulary tier directory" and even the name convention stops mattering.)

## The one exemption

A vocabulary package importing its own tier is not a violation — having one is
the whole point of the tier. Nothing else is exempt. `site-templates/` used to
be: consumer-style scaffolding that was *supposed* to look like an app, so a
`@/` self-alias read as legitimate there. That lineage was deleted (`8e6c123`),
and the exemption went with it on the standing ground that every package under
`packages/` is library code, so neither a consumer alias nor another product's
vocabulary has any business in one.

## The server-entry rule

A second, independent rule: a SERVER ENTRY — any module inside a package's
`src/` that sits under a `server/` directory, or is named `server.ts` /
`server.tsx`, or is the file a `package.json` export under a server subpath
resolves to (a subpath segment that is `server` or ends in `-server`:
`@adh-sdk/auth/server`, `@adh-sdk/data/adh-sites/server`,
`@adh-sdk/adh/profile-server`, ...) — may not reach a `"use client"` module through a
VALUE import, directly or through any chain of them. Next.js turns every export
of a client module into a client reference on the server, so a server component
that calls one gets a reference, not the function, and fails at request time
with an error that names neither file. Type-only imports (`import type`,
`export type`, and a braced list whose every name is `type`-marked) are erased
and are not followed. Workspace packages are followed through their
`package.json` `exports` `development` condition (the `src` file), and the walk
goes on through every module with no directive, barrels included.

Calling is what breaks; RENDERING is the supported pattern. A server component
may render a client component, because React serialises the reference and the
browser runs it. So one edge into a `"use client"` module is allowed, and only
one shape of it (`renders_only`): a `.tsx` whose every value binding from that
module is a PascalCase name used only as a JSX element tag (`<Name …>`, never
`<Name.member>`, a call, a prop value or a re-export), or an `import()` that is
the whole loader of a `next/dynamic` call. Everything else — a call, a property
read, passing it on as a value, a namespace import, a re-export, any other
dynamic import — is reported. There are no file exemptions.

Catches the ban in EVERY import form — `from '…'` (default/named import +
re-export), a side-effect `import '…'`, a dynamic `import('…')`, and a
`require('…')`. stdlib-only, Python-3.9-safe."""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

from boundary_exemptions import EXEMPT_FILES

DEFAULT_ROOT = Path(__file__).resolve().parent.parent / "packages"

#  The vocabulary tier's name prefix. `_is_vocabulary` compares on a name
#  BOUNDARY, never a bare prefix, so a future `@adh-sdk/adhesive` would
#  be mechanism — as it should be — rather than silently banned.
VOCAB_PREFIX = "@adh-sdk/adh"

# Any import/require form immediately followed by a quoted specifier. Group 1 is
# the specifier itself, so each match can be judged against the discovered
# vocabulary set and the `@/` rule:
#   from '…' / export … from '…'   default/named import + re-export
#   import '…'                      side-effect import (no binding)
#   import('…')                     dynamic import
#   require('…')                    CommonJS require
SPEC_RE = re.compile(
    r"(?:from\s+['\"]|import\s+['\"]|import\s*\(\s*['\"]|require\s*\(\s*['\"])"
    r"([^'\"]+)"
)

SRC_SUFFIXES = (".ts", ".tsx")
#  `dist` is scanned only under --include-dist, which adh's CI passes. The
#  toolkit COMMITS `adh/dist`, and every consumer's `import`/`types` export
#  conditions resolve straight to it — a repo that checks out the pin without
#  building never reads src/ at all. Skipping dist would exempt the only
#  artifact that actually ships from the one gate whose whole premise is "what
#  does a consumer resolve?": a stale or hand-added dist file carrying a
#  vocabulary specifier would pass here and ship. The toolkit's own `lint` skips
#  it because dist is gitignored there and rebuilt from the src this same run
#  already checked.
DIST_SUFFIXES = (".js", ".jsx", ".mjs")

PRUNE = {"node_modules", ".turbo", ".next", ".git"}


def repo_root_for(root: Path) -> "Path | None":
    """The repository root that `EXEMPT_FILES` keys are written relative to.

    The keys are repo-root-relative (`packages/web/packages/<pkg>/src/<file>`),
    and they have to mean the same thing no matter how deep `--root` points.
    Deriving them from `root.parent` did not: this repo's own lint passes the
    default `<repo>/packages` and got the right key, while adh's CI wrapper
    passes `<repo>/packages/web/packages` — two levels deeper — and every key
    lost its `packages/web/` prefix, so all fifteen entries read as stale and
    the guard returned 1 before reporting or suppressing anything.

    So walk UP from the scanned root to the checkout that contains it. `.git`
    is the marker: a directory in a normal clone, a file in a submodule
    checkout (which is how adh's CI sees this repo), and `Path.exists()`
    covers both. Returning None means "this tree is not in a checkout" — the
    caller turns that into exit 2, because a guard that cannot compute the key
    an exemption is written in cannot judge the exemption list either."""
    resolved = root.resolve()
    for candidate in (resolved, *resolved.parents):
        if (candidate / ".git").exists():
            return candidate
    return None


def package_prefix(repo_rel_path: str) -> "str | None":
    """The package a repo-relative scanned file belongs to, or None.

    `source_files` only ever yields paths under a package's `src/` or `dist/`,
    so the first such component is the package boundary:
    `packages/web/packages/features/teams/{src,dist}/…` -> `…/features/teams`.
    This is what lets ONE exemption cover a module in both trees."""
    parts = repo_rel_path.split("/")
    for i, part in enumerate(parts):
        if part in ("src", "dist"):
            return "/".join(parts[:i])
    return None


def _is_vocabulary(name: str) -> bool:
    """True for `@adh-sdk/adh` and `@adh-sdk/adh-*`, false for
    `@adh-sdk/adhesive`. Matching on a boundary rather than a bare
    prefix is what keeps the derived ban from over-reaching."""
    return name == VOCAB_PREFIX or name.startswith(VOCAB_PREFIX + "-")


def vocabulary_packages(root: Path) -> dict[str, Path]:
    """Discover the vocabulary tier: npm name -> package directory.

    Walks for `package.json` rather than globbing a fixed depth, so nesting a
    package one level deeper (as `features/*` already does) cannot hide it."""
    found: dict[str, Path] = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in PRUNE and d != "dist"]
        if "package.json" not in filenames:
            continue
        try:
            name = json.loads((Path(dirpath) / "package.json").read_text()).get("name", "")
        except (ValueError, OSError):
            continue
        if _is_vocabulary(name):
            found[name] = Path(dirpath)
    return found


def imports_vocabulary(specifier: str, vocab: "dict[str, Path] | set" ) -> str | None:
    """The vocabulary package `specifier` reaches, or None.

    Compares on a package boundary — exact name, or name followed by `/` for a
    subpath export — so `@adh-sdk/adh-registry` is not matched by the
    `@adh-sdk/adh` entry, and neither is a same-prefix stranger."""
    for name in vocab:
        if specifier == name or specifier.startswith(name + "/"):
            return name
    return None


def is_comment_line(line: str) -> bool:
    """A line whose CODE is a comment (a `//` line comment or a `/* … */` /
    JSDoc `*` continuation): example-import snippets in doc blocks are not real
    imports and must not trip the guard — the toolkit's own JSDoc shows
    consumers importing packages by name, and a guard that matched those could
    never go green. A real import/require statement never starts with a comment
    marker, so skipping these cannot hide a violation. Only whole comment LINES
    are skipped, never a trailing comment after code: a guard that under-reports
    is worse than one that occasionally over-reports."""
    return line.lstrip().startswith(("//", "*", "/*"))


def source_files(root: Path, include_dist: bool = False) -> list[Path]:
    """Every source file under a `src/` directory (plus `dist/` when asked),
    pruning `node_modules` DURING traversal (in-place `dirnames[:]`) so it is
    never enumerated — rather than rglob-then-filter, which walks node_modules
    first."""
    suffixes = SRC_SUFFIXES + (DIST_SUFFIXES if include_dist else ())
    roots = {"src", "dist"} if include_dist else {"src"}
    files: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in PRUNE]
        parts = Path(dirpath).relative_to(root).parts
        if not roots & set(parts):
            continue
        for name in filenames:
            if name.endswith(suffixes):
                files.append(Path(dirpath) / name)
    return sorted(files)  # stable CI output; os.walk order is filesystem order


def find_violations(root: Path, include_dist: bool = False) -> list[tuple[Path, int, str, str]]:
    """(path, lineno, specifier, why) for every boundary violation under root."""
    vocab = vocabulary_packages(root)
    exempt_dirs = list(vocab.values())
    violations: list[tuple[Path, int, str, str]] = []

    for path in source_files(root, include_dist):
        #  A vocabulary package importing its own tier is the whole point of the
        #  tier; only MECHANISM packages are constrained. This is the only
        #  exemption there is — see the module docstring.
        in_vocab = any(d == path.parent or d in path.parents for d in exempt_dirs)

        try:
            lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        except OSError:
            continue
        for lineno, line in enumerate(lines, 1):
            if is_comment_line(line):
                continue
            for spec in SPEC_RE.findall(line):
                if spec.startswith("@/"):
                    violations.append((path, lineno, spec, "consumer-app self-alias"))
                    continue
                if in_vocab:
                    continue
                hit = imports_vocabulary(spec, vocab)
                if hit:
                    violations.append((path, lineno, spec, f"adh vocabulary tier ({hit})"))
    return violations


# ---------------------------------------------------------------- server entries

#  Every static import or re-export with a `from`, captured whole so its clause
#  can be judged type-only or not. DOTALL because a braced list spans lines.
_FROM_RE = re.compile(
    r"(?:^|[;\n])\s*(import|export)\s+(type\s+)?([^;'\"]*?)\s+from\s+['\"]([^'\"]+)['\"]",
    re.DOTALL,
)
#  A side-effect import, and a dynamic import(): both always load the module.
_BARE_RE = re.compile(
    r"(?:^|[;\n])\s*import\s+['\"]([^'\"]+)['\"]|import\s*\(\s*['\"]([^'\"]+)['\"]",
)
_LINE_COMMENT_RE = re.compile(r"^\s*//.*$", re.MULTILINE)
_BLOCK_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)
_CLIENT_DIRECTIVE_RE = re.compile(r"""^\s*(['"])use client\1\s*;?""")
_RESOLVE_SUFFIXES = (".ts", ".tsx", "/index.ts", "/index.tsx")


def _strip_comments(text: str) -> str:
    return _LINE_COMMENT_RE.sub("", _BLOCK_COMMENT_RE.sub("", text))


def has_client_directive(text: str) -> bool:
    """True when the module's first statement is the `"use client"` directive
    (comments and blank lines before it are allowed, as the language allows)."""
    return bool(_CLIENT_DIRECTIVE_RE.match(_strip_comments(text)))


def _type_only(clause: str) -> bool:
    """A `{ type A, type B }` clause: every name `type`-marked, so the whole
    import is erased. A default or namespace binding is a value."""
    clause = clause.strip()
    if not (clause.startswith("{") and clause.endswith("}")):
        return False
    names = [n.strip() for n in clause[1:-1].split(",") if n.strip()]
    return bool(names) and all(n.startswith("type ") for n in names)


def value_statements(text: str) -> list[tuple[str, str, str]]:
    """(specifier, kind, clause) for every statement that LOADS a module at
    runtime. kind is `import` / `export` for a `from` statement that is not
    type-only (clause is its binding list), `bare` for a side-effect import and
    `dynamic` for an import() (clause empty for both)."""
    code = _strip_comments(text)
    found: list[tuple[str, str, str]] = []
    for kind, type_kw, clause, spec in _FROM_RE.findall(code):
        if type_kw or _type_only(clause):
            continue
        found.append((spec, kind, clause))
    for bare, dynamic in _BARE_RE.findall(code):
        found.append((bare, "bare", "") if bare else (dynamic, "dynamic", ""))
    return found


def value_specifiers(text: str) -> list[str]:
    """The specifiers a module LOADS at runtime: every import/re-export that is
    not type-only, every side-effect import and every dynamic import()."""
    return [spec for spec, _kind, _clause in value_statements(text)]


_COMPONENT_NAME_RE = re.compile(r"^[A-Z][A-Za-z0-9_$]*$")
_IDENT_RE = re.compile(r"^[A-Za-z_$][\w$]*$")


def import_bindings(clause: str) -> "list[str] | None":
    """The local VALUE names an import clause binds (`type`-marked names are
    erased and left out), or None for a namespace import (`* as ns`) or a
    clause this cannot read: neither can be proven render-only."""
    clause = clause.strip()
    names: list[str] = []
    brace = clause.find("{")
    head = clause if brace < 0 else clause[:brace]
    if brace >= 0:
        if not clause.endswith("}"):
            return None
        for item in clause[brace + 1:-1].split(","):
            item = item.strip()
            if not item or item.startswith("type "):
                continue
            local = item.split(" as ")[-1].strip()
            if not _IDENT_RE.match(local):
                return None
            names.append(local)
    for part in head.split(","):
        part = part.strip()
        if not part:
            continue
        if part.startswith("*") or not _IDENT_RE.match(part):
            return None
        names.append(part)
    return names


def used_only_as_jsx(code: str, name: str) -> bool:
    """True when every reference to `name` in `code` is a JSX element tag —
    `<Name` or `</Name`, never `<Name.member`. A call, a property read, an
    argument, an assignment, a `typeof`, even a mention in a string: any other
    occurrence is a use of the VALUE, and is enough to say no."""
    for m in re.finditer(r"(?<![\w$.])" + re.escape(name) + r"(?![\w$])", code):
        before = code[:m.start()].rstrip()
        if not (before.endswith("<") or before.endswith("</")):
            return False
        if code[m.end():].lstrip().startswith("."):
            return False
    return True


def next_dynamic_loaders(code: str, spec: str) -> int:
    """How many `import('spec')` calls in `code` are the whole loader of a
    `next/dynamic` call: `dynamic(() => import('spec'))`, optionally followed
    by `.then((m) => m.Export)` and nothing else. next/dynamic only ever renders
    what its loader resolves to, so such an import is a render, not a call."""
    names = [
        n for s, kind, clause in value_statements(code)
        if s == "next/dynamic" and kind == "import"
        for n in (import_bindings(clause) or [])
    ]
    count = 0
    for name in names:
        pattern = (
            r"(?<![\w$.])" + re.escape(name)
            + r"\s*\(\s*(?:async\s*)?\(\s*\)\s*=>\s*import\s*\(\s*['\"]" + re.escape(spec)
            + r"['\"]\s*\)\s*(?:\.then\s*\(\s*\(?\s*([A-Za-z_$][\w$]*)\s*\)?\s*=>\s*\1\s*\.\s*"
            r"[A-Za-z_$][\w$]*\s*,?\s*\)\s*)?[,)]"
        )
        count += len(re.findall(pattern, code))
    return count


def renders_only(importer: Path, text: str, spec: str) -> bool:
    """Whether `importer` only RENDERS what it loads from `spec`.

    A server component may render a client component: React serialises the
    client reference into the payload and the browser runs it. What it may not
    do is call one, read a property off it, or hand it on as a value, because on
    the server every export of a `"use client"` module is a reference, not the
    function. So the edge is allowed exactly when every statement that loads
    `spec` is one of:

      * an `import` in a `.tsx` whose value bindings are all PascalCase
        component names, each appearing in the file only as a JSX element tag;
      * an `import('spec')` that is the whole loader of a `next/dynamic` call
        (see `next_dynamic_loaders`).

    A re-export, a side-effect import, a namespace import and any other
    dynamic import are values, and are never allowed."""
    statements = [s for s in value_statements(text) if s[0] == spec]
    if not statements:
        return False
    code = _strip_comments(text)
    bindings: list[str] = []
    dynamic_count = 0
    for _spec, kind, clause in statements:
        if kind == "dynamic":
            dynamic_count += 1
            continue
        if kind != "import":
            return False
        names = import_bindings(clause)
        if names is None:
            return False
        bindings.extend(names)
    if dynamic_count and next_dynamic_loaders(code, spec) != dynamic_count:
        return False
    if not bindings:
        #  `import {} from 'spec'` binds nothing and renders nothing: a load.
        return dynamic_count > 0
    if importer.suffix != ".tsx":
        return False
    if not all(_COMPONENT_NAME_RE.match(n) for n in bindings):
        return False
    #  The import statements themselves are the one place a binding may appear
    #  outside JSX, so judge the rest of the module with them cut out.
    rest = _FROM_RE.sub("\n", code)
    return all(used_only_as_jsx(rest, n) for n in bindings)


def workspace_packages(root: Path) -> dict[str, Path]:
    """Every package under root: npm name -> package directory."""
    found: dict[str, Path] = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in PRUNE and d != "dist"]
        if "package.json" not in filenames:
            continue
        try:
            name = json.loads((Path(dirpath) / "package.json").read_text()).get("name", "")
        except (ValueError, OSError):
            continue
        if name:
            found[name] = Path(dirpath)
    return found


def _resolve_file(base: Path) -> "Path | None":
    if base.is_file() and base.suffix in SRC_SUFFIXES:
        return base
    stem = base.with_suffix("") if base.suffix in (".js", ".jsx", ".mjs") else base
    for suffix in _RESOLVE_SUFFIXES:
        cand = Path(str(stem) + suffix)
        if cand.is_file():
            return cand
    return None


def _resolve_package(spec: str, packages: dict[str, Path]) -> "Path | None":
    """A workspace specifier -> the src file its `development` export names.
    A package without one (or a specifier outside the workspace) is None: it is
    not this tree's code, and the rule is about this tree's client modules."""
    for name, pkg_dir in packages.items():
        if spec != name and not spec.startswith(name + "/"):
            continue
        subpath = "." + spec[len(name):]
        try:
            exports = json.loads((pkg_dir / "package.json").read_text()).get("exports")
        except (ValueError, OSError):
            return None
        entry = exports.get(subpath) if isinstance(exports, dict) else None
        target = entry.get("development") if isinstance(entry, dict) else None
        return _resolve_file(pkg_dir / target) if isinstance(target, str) else None
    return None


def resolve_specifier(spec: str, importer: Path, packages: dict[str, Path]) -> "Path | None":
    if spec.startswith("."):
        return _resolve_file((importer.parent / spec).resolve())
    return _resolve_package(spec, packages)


SERVER_FILE_NAMES = ("server.ts", "server.tsx")


def is_server_subpath(subpath: str) -> bool:
    """A package export subpath published for servers: one of its segments is
    `server` or ends in `-server` (`./server`, `./adh-sites/server`,
    `./profile-server`)."""
    return any(seg == "server" or seg.endswith("-server") for seg in subpath.split("/")[1:])


def server_export_entries(packages: dict[str, Path]) -> frozenset[Path]:
    """The src file every server subpath export resolves to, through its
    `development` condition (or a bare string target)."""
    found: set[Path] = set()
    for pkg_dir in packages.values():
        try:
            exports = json.loads((pkg_dir / "package.json").read_text()).get("exports")
        except (ValueError, OSError):
            continue
        if not isinstance(exports, dict):
            continue
        for subpath, entry in exports.items():
            if not isinstance(subpath, str) or not is_server_subpath(subpath):
                continue
            target = entry.get("development") if isinstance(entry, dict) else entry
            if not isinstance(target, str):
                continue
            resolved = _resolve_file(pkg_dir / target)
            if resolved is not None:
                found.add(resolved.resolve())
    return frozenset(found)


def is_server_entry(path: Path, root: Path, export_entries: "frozenset[Path]" = frozenset()) -> bool:
    """A src module that a server may load as an entry, tests excluded: one under
    a `server/` directory, one named `server.ts`/`server.tsx`, or one a package
    export under a server subpath resolves to (`export_entries`)."""
    parts = path.relative_to(root).parts
    if "src" not in parts or "__tests__" in parts:
        return False
    if path.name.endswith((".test.ts", ".test.tsx", ".test-d.ts")):
        return False
    if path.name in SERVER_FILE_NAMES:
        return True
    if path.resolve() in export_entries:
        return True
    return "server" in parts[parts.index("src") + 1:-1]


def find_server_client_imports(root: Path) -> list[tuple[Path, list[Path]]]:
    """(server entry, chain) for every server entry that reaches a `"use client"`
    module through value imports. The chain runs from the entry's first import
    to the client module itself."""
    packages = workspace_packages(root)
    export_entries = server_export_entries(packages)
    texts: dict[Path, str] = {}

    def text(path: Path) -> str:
        if path not in texts:
            try:
                texts[path] = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                texts[path] = ""
        return texts[path]

    found: list[tuple[Path, list[Path]]] = []
    for entry in source_files(root):
        if not is_server_entry(entry, root, export_entries):
            continue
        #  Breadth-first, so the chain reported is the shortest one.
        parent: dict[Path, "Path | None"] = {entry.resolve(): None}
        queue = [entry.resolve()]
        hit: "Path | None" = None
        while queue and hit is None:
            current = queue.pop(0)
            for spec in dict.fromkeys(value_specifiers(text(current))):
                target = resolve_specifier(spec, current, packages)
                if target is None:
                    continue
                target = target.resolve()
                if target in parent:
                    continue
                if has_client_directive(text(target)):
                    #  Rendering a client component is the supported pattern,
                    #  and the walk stops at the client boundary either way.
                    #  The target is NOT marked visited, so another module that
                    #  reaches it as a value is still reported.
                    if renders_only(current, text(current), spec):
                        continue
                    parent[target] = current
                    hit = target
                    break
                parent[target] = current
                queue.append(target)
        if hit is not None:
            chain: list[Path] = []
            node: "Path | None" = hit
            while node is not None and node != entry.resolve():
                chain.append(node)
                node = parent[node]
            found.append((entry, list(reversed(chain))))
    return found


def accepted_specifiers(
    violations: "list[tuple[Path, int, str, str]]",
    exemptions: "frozenset[str]",
    key,
) -> "dict[str, set[str]]":
    """package -> the specifiers its EXEMPTED src files are allowed to import.

    An exemption names one `src/` module, but tsup externalises workspace
    dependencies, so the identical specifier survives verbatim into that
    package's bundled `dist/` — under a filename (`dist/index.js`) that no
    per-module exemption can name. Without this, `--include-dist` (the one flag
    adh's CI wrapper exists to pass) re-reported all fifteen already-accepted
    violations, and the only way out would have been writing the list twice.

    Deriving the accepted set from the exempted files themselves keeps one
    exemption meaning "this import is accepted for this module": a NEW
    specifier appearing in dist is still reported, because nothing in that
    package's exempted src accepts it."""
    accepted: dict[str, set[str]] = {}
    for path, _, spec, _ in violations:
        rel = key(path)
        if rel not in exemptions:
            continue
        pkg = package_prefix(rel)
        if pkg is not None:
            accepted.setdefault(pkg, set()).add(spec)
    return accepted


def is_exempt(rel: str, spec: str, exemptions: "frozenset[str]",
              accepted: "dict[str, set[str]]") -> bool:
    """Whether one violation is covered — directly, or as the dist echo of an
    exempted src module in the same package (see `accepted_specifiers`)."""
    if rel in exemptions:
        return True
    pkg = package_prefix(rel)
    if pkg is None or not rel.startswith(pkg + "/dist/"):
        return False
    return spec in accepted.get(pkg, ())


def main(argv: "list[str] | None" = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", type=Path, default=DEFAULT_ROOT,
                    help="packages/ directory to scan (default: this toolkit's)")
    ap.add_argument("--include-dist", action="store_true",
                    help="also scan built dist/ output (adh CI passes this)")
    ap.add_argument("--exempt", action="append", default=None,
                    help="repo-relative path exempted from the adh-vocabulary ban "
                         "(may repeat); defaults to boundary_exemptions.EXEMPT_FILES "
                         "when omitted, so a test can inject its own list")
    ap.add_argument("--no-exempt", action="store_true",
                    help="suppress nothing: report every violation, including the "
                         "ones EXEMPT_FILES covers. This is how you re-derive the "
                         "exemption list instead of trusting it -- run it, and the "
                         "output should name exactly the paths that file lists")
    args = ap.parse_args(argv)
    if args.no_exempt:
        #  `--exempt` appends, so it cannot express the empty set: passing no
        #  flag means "use the defaults", and there is no value that means
        #  "use none". Without this flag the only way to see the unsuppressed
        #  list is to import find_violations() and call it by hand, which is
        #  what a reviewer had to do. An exemption list nobody can re-derive
        #  from the command line is a list you have to take on faith, and this
        #  guard exists precisely so that nothing here rests on faith.
        exemptions: "frozenset[str]" = frozenset()
    elif args.exempt is not None:
        exemptions = frozenset(args.exempt)
    else:
        exemptions = EXEMPT_FILES

    if not args.root.is_dir():
        print(f"packages root not found: {args.root}", file=sys.stderr)
        return 2

    vocab = vocabulary_packages(args.root)
    if not vocab:
        #  A guard whose banned set is empty cannot fail. That is the exact
        #  failure this script was rewritten to end, so it is an error, not a
        #  pass: either the tree moved or the naming convention changed, and
        #  both need a human.
        print(
            f"no vocabulary-tier packages found under {args.root} — the guard would "
            f"scan {len(source_files(args.root, args.include_dist))} files and be "
            "incapable of reporting a violation. Refusing to report clean.",
            file=sys.stderr,
        )
        return 2

    repo_root = repo_root_for(args.root)
    if repo_root is None:
        #  Without a checkout root there is no way to build the key an
        #  exemption is written in, so every entry would read as stale and the
        #  guard would blame the list for its own ignorance. Exit 2: could not
        #  check, not "clean" and not "violation".
        print(
            f"cannot locate the repository root above {args.root} (no .git in any "
            "parent) — EXEMPT_FILES keys are repo-root-relative and cannot be "
            "computed. Refusing to judge the exemption list.",
            file=sys.stderr,
        )
        return 2

    violations = find_violations(args.root, args.include_dist)

    def repo_rel(path: Path) -> str:
        """Path relative to the repo root, matching the form EXEMPT_FILES is
        written in — the same key whatever depth `--root` points at."""
        try:
            return path.resolve().relative_to(repo_root).as_posix()
        except ValueError:
            return path.as_posix()

    matched_paths = {repo_rel(path) for path, _, _, _ in violations}
    accepted = accepted_specifiers(violations, exemptions, repo_rel)
    suppressed = [v for v in violations if is_exempt(repo_rel(v[0]), v[2], exemptions, accepted)]
    reported = [v for v in violations if not is_exempt(repo_rel(v[0]), v[2], exemptions, accepted)]

    #  An exemption that matches nothing is a stale entry — either the
    #  underlying violation was fixed (great: shrink the list) or the entry
    #  was typo'd/never real. Either way it is a lie the guard must not keep
    #  telling, so it fails loudly rather than silently forgiving a path that
    #  poses no risk.
    stale = sorted(exemptions - matched_paths)
    if stale:
        for path in stale:
            print(f"stale exemption: {path}", file=sys.stderr)
        return 1

    server_client = find_server_client_imports(args.root)
    for entry, chain in server_client:
        print(
            f"{entry}: server entry reaches a \"use client\" module: "
            + " -> ".join(repo_rel(p) for p in chain),
            file=sys.stderr,
        )
    if server_client:
        print(
            f"\n{len(server_client)} server entr{'y' if len(server_client) == 1 else 'ies'} "
            "import a \"use client\" module. Next.js hands a server component a client "
            "reference for every export of one, so move what the server needs into a module "
            "with no directive and import it from there (or import only its types).",
            file=sys.stderr,
        )

    for path, lineno, spec, why in reported:
        print(f"{path}:{lineno}: imports {spec!r} — {why}", file=sys.stderr)
    if reported:
        print(
            f"\n{len(reported)} boundary violation(s). A portable "
            "@adh-sdk package must not import the adh vocabulary tier "
            f"({', '.join(sorted(vocab))}); inject the value through a seam instead.",
            file=sys.stderr,
        )
    if server_client or reported:
        return 1

    if suppressed:
        exempt_file_count = len({repo_rel(v[0]) for v in suppressed})
        print(
            f"check_boundaries: {len(suppressed)} violation(s) suppressed across "
            f"{exempt_file_count} file(s) covered by {len(exemptions)} exemption(s)"
        )
    print(f"boundary check OK ({len(source_files(args.root, args.include_dist))} files, "
          f"{len(vocab)} vocabulary packages banned to mechanism tier)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
