#!/usr/bin/env python3
"""Regression tests for check_boundaries.py — above all, that it CAN fail.

The two guards this replaced both banned `@adh-shared/` and `@adh/`, namespaces
that stopped existing three days after the guards were written. Each then walked
the whole tree, matched nothing that could exist, and printed "clean" on every
run. Nobody noticed, because a passing guard and a blind guard are the same
output. Case 1 is the fix: plant a violation, assert it is reported. Every other
case exists to keep the ban from over-reaching once it can actually bite.

Plain asserts, no framework.
Run: python3 tools/check_boundaries_test.py   (exit 0 = pass)."""
from __future__ import annotations

import importlib.util
import json
import sys
import tempfile
from pathlib import Path

_SPEC = importlib.util.spec_from_file_location(
    "check_boundaries_under_test", Path(__file__).resolve().parent / "check_boundaries.py"
)
guard = importlib.util.module_from_spec(_SPEC)
sys.modules["check_boundaries_under_test"] = guard
_SPEC.loader.exec_module(guard)

cases: list[tuple[str, object, object]] = []


def check(name, got, want):
    cases.append((name, got, want))


def make_tree(tmp: str, files: dict[str, str], packages: dict[str, str],
              prefix: str = "") -> Path:
    """packages: dir -> npm name. files: relative path -> contents.

    `prefix` nests the packages one or more levels below `packages/`, the way
    this repo's real `packages/web/packages/<pkg>` layout does, so a test can
    pass a `--root` deeper than the prefix an exemption key is written with.

    The `.git` marker is what `repo_root_for` finds: exemption keys are
    repo-root-relative, and a fixture without a checkout root is not the tree
    the guard is ever run against."""
    (Path(tmp) / ".git").mkdir(exist_ok=True)
    root = Path(tmp) / "packages"
    if prefix:
        root = root / prefix
    for d, name in packages.items():
        p = root / d
        p.mkdir(parents=True, exist_ok=True)
        (p / "package.json").write_text(json.dumps({"name": name}))
    for rel, body in files.items():
        f = root / rel
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(body)
    return root


PKGS = {
    "mechanism-fixture": "@adh-sdk/mechanism-fixture",
    "adh": "@adh-sdk/adh",
    "adh-registry": "@adh-sdk/adh-registry",
}

# ---------------------------------------------------------------- the point

# (1) THE regression: a mechanism package importing the vocabulary tier is
#     reported. If this ever passes silently the guard is blind again.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "mechanism-fixture/src/x.ts": "import { SITES } from '@adh-sdk/adh-registry'\n",
    }, PKGS)
    v = guard.find_violations(root)
    check("mechanism -> vocabulary is a violation", [(p.name, s) for p, _, s, _ in v],
          [("x.ts", "@adh-sdk/adh-registry")])

# (2) The banned set is DISCOVERED from the tree, not listed in the source.
#     A newly added `adh-*` package is banned with no edit to the guard.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "mechanism-fixture/src/x.ts": "import x from '@adh-sdk/adh-brandnew'\n",
    }, {**PKGS, "adh-brandnew": "@adh-sdk/adh-brandnew"})
    check("a brand-new adh-* package is banned automatically",
          len(guard.find_violations(root)), 1)

# (3) An empty vocabulary set means the guard cannot fail — so main() must
#     REFUSE to report clean rather than exit 0 over a tree it cannot judge.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {"mechanism-fixture/src/x.ts": "export const x = 1\n"},
                     {"mechanism-fixture": "@adh-sdk/mechanism-fixture"})
    check("no vocabulary packages -> refuses to pass", guard.main(["--root", str(root)]), 2)

# ---------------------------------------------------------------- direction

# (4) The legal direction. Vocabulary importing mechanism is the whole design.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "adh/src/Header.tsx": "import { Button } from '@adh-sdk/mechanism-fixture'\n",
    }, PKGS)
    check("vocabulary -> mechanism is fine", guard.find_violations(root), [])

# (5) …and a vocabulary package importing its own tier is not a violation.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "adh/src/Header.tsx": "import { SITES } from '@adh-sdk/adh-registry'\n",
    }, PKGS)
    check("vocabulary -> vocabulary is fine", guard.find_violations(root), [])

# ---------------------------------------------------------------- precision

# (6) Boundary matching, not prefix matching. `adh` must not swallow
#     `adh-registry`'s specifier, and no `adh*` string may be banned by accident.
check("adh does not prefix-match adhesive", guard._is_vocabulary("@adh-sdk/adhesive"), False)
check("adh-registry is vocabulary", guard._is_vocabulary("@adh-sdk/adh-registry"), True)
check("adh itself is vocabulary", guard._is_vocabulary("@adh-sdk/adh"), True)
check("a mechanism-tier name is not vocabulary", guard._is_vocabulary("@adh-sdk/mechanism-fixture"), False)
check("subpath of adh matches adh, not adh-registry",
      guard.imports_vocabulary("@adh-sdk/adh/header",
                               {"@adh-sdk/adh": None, "@adh-sdk/adh-registry": None}),
      "@adh-sdk/adh")
check("a same-prefix stranger matches nothing",
      guard.imports_vocabulary("@adh-sdk/adhesive", {"@adh-sdk/adh": None}), None)

# (7) Every import form, since a guard that catches only `from` is a guard with
#     three holes in it.
FORMS = {
    "from": "import { a } from '@adh-sdk/adh'\n",
    "re-export": "export { a } from '@adh-sdk/adh'\n",
    "side-effect": "import '@adh-sdk/adh/styles.css'\n",
    "dynamic": "const m = await import('@adh-sdk/adh')\n",
    "require": "const m = require('@adh-sdk/adh')\n",
}
for form, body in FORMS.items():
    with tempfile.TemporaryDirectory() as tmp:
        root = make_tree(tmp, {"mechanism-fixture/src/x.ts": body}, PKGS)
        check(f"caught in {form} form", len(guard.find_violations(root)), 1)

# (8) Doc-comment example imports are not dependencies — the toolkit's own JSDoc
#     shows consumers importing by name, and a guard that matched those could
#     never go green. But a TRAILING comment after real code must still count.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "mechanism-fixture/src/doc.ts": "// import { A } from '@adh-sdk/adh'\n"
                         " * import { B } from '@adh-sdk/adh'\n"
                         "/* import { C } from '@adh-sdk/adh' */\n",
        "mechanism-fixture/src/real.ts": "import { D } from '@adh-sdk/adh' // still a real import\n",
    }, PKGS)
    v = guard.find_violations(root)
    check("comment lines are skipped, trailing comments are not",
          sorted(p.name for p, _, _, _ in v), ["real.ts"])

# ---------------------------------------------------------------- the exemption

# (9) The `@/` ban is ABSOLUTE — there is no scaffolding exemption any more. The
#     `site-templates/` lineage that had one was deleted in `8e6c123`, and a
#     dormant exemption is how a guard quietly stops guarding. A vocabulary
#     package reaching its own tier stays legitimate, and that is the only thing
#     this script forgives.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "adh/src/uses-own-tier.ts": "import { SITES } from '@adh-sdk/adh-registry'\n",
        "adh/src/aliased.tsx": "import { Nav } from '@/components/nav'\n",
        "mechanism-fixture/src/x.ts": "import { Nav } from '@/components/nav'\n",
    }, PKGS)
    v = guard.find_violations(root)
    check("vocabulary may reach its own tier, but nobody may use @/",
          sorted((p.name, s) for p, _, s, _ in v),
          [("aliased.tsx", "@/components/nav"), ("x.ts", "@/components/nav")])

# (10) dist/ is scanned only when asked. adh's CI passes --include-dist because
#      the built dist is what consumers actually resolve.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "mechanism-fixture/dist/x.js": "import { a } from '@adh-sdk/adh'\n",
    }, PKGS)
    check("dist skipped by default", guard.find_violations(root), [])
    check("dist scanned with --include-dist",
          len(guard.find_violations(root, include_dist=True)), 1)

# (11) node_modules is pruned, not filtered — a vendored copy of a package must
#      not register as a vocabulary package nor as a source file.
with tempfile.TemporaryDirectory() as tmp:
    root = make_tree(tmp, {
        "mechanism-fixture/node_modules/@adh-sdk/adh-fake/package.json":
            '{"name": "@adh-sdk/adh-fake"}',
        "mechanism-fixture/node_modules/junk/src/x.ts": "import a from '@adh-sdk/adh'\n",
        "mechanism-fixture/src/ok.ts": "export const ok = 1\n",
    }, PKGS)
    check("node_modules contributes no packages",
          "@adh-sdk/adh-fake" in guard.vocabulary_packages(root), False)
    check("node_modules contributes no sources", guard.find_violations(root), [])

# ---------------------------------------------------------------- server entries

SERVER_PKGS = {
    "lib": "@adh-sdk/lib",
    "other": "@adh-sdk/other",
    "adh": "@adh-sdk/adh",
}
OTHER_PKG_JSON = json.dumps({
    "name": "@adh-sdk/other",
    "exports": {
        ".": {"development": "./src/index.ts"},
        "./client": {"development": "./src/client.ts"},
    },
})


def _server_hits(files: dict[str, str]) -> list[tuple[str, list[str]]]:
    with tempfile.TemporaryDirectory() as tmp:
        root = make_tree(tmp, files, SERVER_PKGS)
        return [
            (entry.relative_to(root).as_posix(), [p.name for p in chain])
            for entry, chain in guard.find_server_client_imports(root)
        ]


# (12) THE server-entry regression: a module under src/server/ that imports a
#      "use client" module is reported. If this passes silently the rule is blind.
check("server entry -> use client module is reported", _server_hits({
    "lib/src/server/index.ts": "export { a } from '../a'\n",
    "lib/src/a.ts": "'use client'\nexport const a = 1\n",
}), [("lib/src/server/index.ts", ["a.ts"])])

# (13) Reached TRANSITIVELY, through a module with no directive of its own.
check("a transitive chain is reported, shortest first", _server_hits({
    "lib/src/server/index.ts": "import { b } from '../b'\nexport const x = b\n",
    "lib/src/b.ts": "import { http } from './http.js'\nexport const b = http\n",
    "lib/src/http.ts": "// header\n\"use client\";\nexport const http = 1\n",
}), [("lib/src/server/index.ts", ["b.ts", "http.ts"])])

# (14) Type-only imports are erased and are NOT followed, in all three spellings.
check("type-only imports are not followed", _server_hits({
    "lib/src/server/index.ts": (
        "import type { A } from '../a'\n"
        "export type { B } from '../a'\n"
        "import {\n  type C,\n  type D,\n} from '../a'\n"
        "export const x: A | B | C | D = null as never\n"
    ),
    "lib/src/a.ts": "'use client'\nexport type A = 1; export type B = 1; export type C = 1; export type D = 1\n",
}), [])

# (15) A braced list with ONE value name is a value import.
check("a mixed type/value list is followed", _server_hits({
    "lib/src/server/index.ts": "import { type A, a } from '../a'\nexport const x: A = a\n",
    "lib/src/a.ts": "'use client'\nexport type A = 1\nexport const a = 1\n",
}), [("lib/src/server/index.ts", ["a.ts"])])

# (16) Workspace packages are followed through their `development` export, and
#      a subpath resolves to its own file.
check("a workspace package subpath is followed to its src", _server_hits({
    "other/package.json": OTHER_PKG_JSON,
    "other/src/index.ts": "export const fine = 1\n",
    "other/src/client.ts": "'use client'\nexport const c = 1\n",
    "lib/src/server/ok.ts": "import { fine } from '@adh-sdk/other'\nexport const y = fine\n",
    "lib/src/server/bad.ts": "import { c } from '@adh-sdk/other/client'\nexport const z = c\n",
}), [("lib/src/server/bad.ts", ["client.ts"])])

# (17) Only server entries are judged: a client module importing a client
#      module, a test under server/, and a "use client" in a comment are all fine.
check("non-entries, tests and commented directives are not reported", _server_hits({
    "lib/src/feature.ts": "import { a } from './a'\nexport const f = a\n",
    "lib/src/a.ts": "'use client'\nexport const a = 1\n",
    "lib/src/server/__tests__/x.test.ts": "import { a } from '../../a'\n",
    "lib/src/server/index.ts": "import { n } from '../n'\nexport const x = n\n",
    "lib/src/n.ts": "// 'use client' is deliberately absent here\nexport const n = 1\n",
}), [])

# (18) The CLI fails on it, and says which module.
with tempfile.TemporaryDirectory() as tmp:
    import subprocess as _sp
    root = make_tree(tmp, {
        "lib/src/server/index.ts": "export { a } from '../a'\n",
        "lib/src/a.ts": "'use client'\nexport const a = 1\n",
    }, SERVER_PKGS)
    run = _sp.run([sys.executable, str(Path(__file__).resolve().parent / "check_boundaries.py"),
                   "--root", str(root), "--no-exempt"], capture_output=True, text=True)
    check("the CLI exits 1 on a server entry reaching a client module", run.returncode, 1)
    check("the CLI names the client module", "lib/src/a.ts" in run.stderr, True)

# (19) A `server.ts` / `server.tsx` anywhere in src is a server entry, not only
#      a module under a `server/` directory.
check("src/**/server.ts and server.tsx are server entries", sorted(_server_hits({
    "lib/src/server.ts": "export { a } from './a'\n",
    "lib/src/profile/server.tsx": "export { a } from '../a'\n",
    "lib/src/a.ts": "'use client'\nexport const a = 1\n",
})), [("lib/src/profile/server.tsx", ["a.ts"]), ("lib/src/server.ts", ["a.ts"])])

# (20) Every package export under a server subpath (a segment that is `server`
#      or ends in `-server`) is a server entry, whatever its file is called;
#      a non-server subpath to a file of the same shape is not.
LIB_EXPORTS_JSON = json.dumps({
    "name": "@adh-sdk/lib",
    "exports": {
        ".": {"development": "./src/index.ts"},
        "./adh-sites/server": {"development": "./src/adh-sites/meta.ts"},
        "./profile-server": "./src/profile/reader.ts",
        "./observer": {"development": "./src/observer.ts"},
    },
})
check("a server-subpath export's file is a server entry", sorted(_server_hits({
    "lib/package.json": LIB_EXPORTS_JSON,
    "lib/src/index.ts": "export { a } from './a'\n",
    "lib/src/adh-sites/meta.ts": "export { a } from '../a'\n",
    "lib/src/profile/reader.ts": "export { a } from '../a'\n",
    "lib/src/observer.ts": "export { a } from './a'\n",
    "lib/src/a.ts": "'use client'\nexport const a = 1\n",
})), [("lib/src/adh-sites/meta.ts", ["a.ts"]), ("lib/src/profile/reader.ts", ["a.ts"])])

check("is_server_subpath reads segments, not substrings", [
    guard.is_server_subpath(s) for s in (
        "./server", "./adh-sites/server", "./profile-server", "./observer", "./servers", ".",
    )
], [True, True, True, False, False, False])

# (21) A test named server.test.ts is still not an entry.
check("a server.test.ts is not an entry", _server_hits({
    "lib/src/server.test.ts": "import { a } from './a'\n",
    "lib/src/a.ts": "'use client'\nexport const a = 1\n",
}), [])

# (22) RENDERING a client component is the supported pattern: a .tsx that uses
#      a PascalCase import from a "use client" module only as a JSX element is
#      not reported, and the walk does not go on into the client module.
CLIENT_WIDGET = "'use client'\nexport function Widget() { return null }\nexport const helper = () => 1\n"
check("a client component rendered as JSX is allowed", _server_hits({
    "lib/src/server.ts": "export { Shell } from './Shell'\n",
    "lib/src/Shell.tsx": (
        "import { Widget } from './Widget'\n"
        "import Other from './Other'\n"
        "export function Shell() {\n"
        "  return <div><Widget a={1} /><Other></Other></div>\n"
        "}\n"
    ),
    "lib/src/Widget.tsx": CLIENT_WIDGET,
    "lib/src/Other.tsx": "'use client'\nexport default function Other() { return null }\n",
}), [])

# (23) CALLING a client export is still reported, PascalCase or not.
check("a call of a client export is still reported", sorted(_server_hits({
    "lib/src/server.ts": "export { Shell } from './Shell'\n",
    "lib/src/Shell.tsx": (
        "import { Widget } from './Widget'\n"
        "export function Shell() { return <div>{Widget()}</div> }\n"
    ),
    "lib/src/server/helper.tsx": (
        "import { helper } from '../Widget'\n"
        "export const n = helper()\n"
    ),
    "lib/src/Widget.tsx": CLIENT_WIDGET,
})), [("lib/src/server.ts", ["Shell.tsx", "Widget.tsx"]),
      ("lib/src/server/helper.tsx", ["Widget.tsx"])])

# (24) A PascalCase import PASSED AS A VALUE (outside a JSX tag) is reported:
#      a prop value, a member read, a re-export, a namespace import.
for label, shell in {
    "passed as a prop value": "import { Widget } from './Widget'\n"
                              "export const Shell = () => <Slot as={Widget} />\n",
    "member read": "import { Widget } from './Widget'\n"
                   "export const Shell = () => <Widget.Item />\n",
    "re-export": "export { Widget } from './Widget'\n",
    "namespace import": "import * as W from './Widget'\n"
                        "export const Shell = () => <W.Widget />\n",
}.items():
    check(f"a client component {label} is reported", _server_hits({
        "lib/src/server.ts": "export * from './Shell'\n",
        "lib/src/Shell.tsx": shell,
        "lib/src/Widget.tsx": CLIENT_WIDGET,
    }), [("lib/src/server.ts", ["Shell.tsx", "Widget.tsx"])])

# (25) The JSX allowance needs a .tsx: a .ts module cannot render, so a
#      PascalCase import there is a value.
check("a .ts importer gets no JSX allowance", _server_hits({
    "lib/src/server.ts": "import { Widget } from './Widget'\nexport const w = 1\n",
    "lib/src/Widget.tsx": CLIENT_WIDGET,
}), [("lib/src/server.ts", ["Widget.tsx"])])

# (26) A render-only edge does not mark the client module visited: a second
#      module that reaches the same client module as a value is still reported.
check("a render-only edge does not hide a later value reach", _server_hits({
    "lib/src/server.ts": "export { Shell } from './Shell'\nexport { h } from './h'\n",
    "lib/src/Shell.tsx": "import { Widget } from './Widget'\nexport const Shell = () => <Widget />\n",
    "lib/src/h.ts": "import { helper } from './Widget'\nexport const h = helper()\n",
    "lib/src/Widget.tsx": CLIENT_WIDGET,
}), [("lib/src/server.ts", ["h.ts", "Widget.tsx"])])

# (27) The walk is transitive through a barrel with no directive: reaching a
#      client hook through a re-exporting index is reported (the `cn` shape).
check("a barrel with no directive does not stop the walk", _server_hits({
    "lib/src/server.ts": "export { Shell } from './Shell'\n",
    "lib/src/Shell.tsx": "import { cn } from './index'\nexport const Shell = () => <i className={cn('a')} />\n",
    "lib/src/index.ts": "export { cn } from './cn'\nexport { useHook } from './useHook'\n",
    "lib/src/cn.ts": "export const cn = (s: string) => s\n",
    "lib/src/useHook.ts": "'use client'\nexport const useHook = () => 1\n",
}), [("lib/src/server.ts", ["Shell.tsx", "index.ts", "useHook.ts"])])

# (28) next/dynamic's loader only ever renders what it resolves, so
#      `dynamic(() => import('x'))` (optionally `.then((m) => m.X)`) is allowed;
#      any other dynamic import of a client module is still reported.
check("a next/dynamic loader of a client component is allowed", _server_hits({
    "lib/src/server.ts": "export { Shell } from './Shell'\n",
    "lib/src/Shell.tsx": (
        "import dynamic from 'next/dynamic'\n"
        "const Lazy = dynamic(() =>\n  import('./Widget').then((m) => m.Widget),\n)\n"
        "const Lazy2 = dynamic(() => import('./Other'))\n"
        "export const Shell = () => <><Lazy /><Lazy2 /></>\n"
    ),
    "lib/src/Widget.tsx": CLIENT_WIDGET,
    "lib/src/Other.tsx": "'use client'\nexport default function Other() { return null }\n",
}), [])
check("a dynamic import outside next/dynamic is reported", _server_hits({
    "lib/src/server.ts": "export const load = () => import('./Widget').then((m) => m.helper())\n",
    "lib/src/Widget.tsx": CLIENT_WIDGET,
}), [("lib/src/server.ts", ["Widget.tsx"])])


def test_a_stale_exemption_fails_the_guard():
    """An exemption matching no real violation is a lie the guard must not keep telling."""
    import subprocess
    import sys
    import tempfile
    from pathlib import Path

    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / ".git").mkdir()  # exemption keys are repo-root-relative
        root = Path(tmp) / "packages"
        (root / "adh-thing" / "src").mkdir(parents=True)
        (root / "adh-thing" / "package.json").write_text(
            '{"name": "@adh-sdk/adh-thing"}', encoding="utf-8"
        )
        (root / "adh-thing" / "src" / "index.ts").write_text("export const a = 1\n", encoding="utf-8")
        (root / "clean" / "src").mkdir(parents=True)
        (root / "clean" / "package.json").write_text(
            '{"name": "@adh-sdk/clean"}', encoding="utf-8"
        )
        (root / "clean" / "src" / "index.ts").write_text("export const b = 2\n", encoding="utf-8")

        result = subprocess.run(
            [
                sys.executable,
                str(Path(__file__).resolve().parent / "check_boundaries.py"),
                "--root",
                str(root),
                "--exempt",
                "packages/clean/src/index.ts",
            ],
            capture_output=True,
            text=True,
        )
        assert result.returncode == 1, "guard accepted an exemption that matched no violation"
        assert "stale exemption" in (result.stdout + result.stderr)


def test_no_exempt_reports_what_the_exemption_list_hides():
    """The exemption list has to be re-derivable, or it is only a claim.

    `--exempt` appends, so no value of it means "none" -- which left the
    unsuppressed list reachable only by importing find_violations() and
    calling it by hand. `--no-exempt` is how a reviewer checks that
    boundary_exemptions.EXEMPT_FILES names the violations that actually
    exist, rather than trusting that it once did.
    """
    import subprocess
    import sys
    import tempfile
    from pathlib import Path

    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / ".git").mkdir()  # exemption keys are repo-root-relative
        root = Path(tmp) / "packages"
        (root / "adh-thing" / "src").mkdir(parents=True)
        (root / "adh-thing" / "package.json").write_text(
            '{"name": "@adh-sdk/adh-thing"}', encoding="utf-8"
        )
        (root / "adh-thing" / "src" / "index.ts").write_text(
            "export const a = 1\n", encoding="utf-8"
        )
        #  A mechanism package reaching for adh vocabulary: a real violation,
        #  of exactly the shape the exempted files have.
        (root / "mech" / "src").mkdir(parents=True)
        (root / "mech" / "package.json").write_text(
            '{"name": "@adh-sdk/mech"}', encoding="utf-8"
        )
        (root / "mech" / "src" / "index.ts").write_text(
            "import { a } from '@adh-sdk/adh-thing'\nexport const b = a\n",
            encoding="utf-8",
        )

        guard = str(Path(__file__).resolve().parent / "check_boundaries.py")
        offender = "packages/mech/src/index.ts"

        def run(*extra):
            return subprocess.run(
                [sys.executable, guard, "--root", str(root), *extra],
                capture_output=True,
                text=True,
            )

        exempted = run("--exempt", offender)
        assert exempted.returncode == 0, (
            "the fixture's exemption did not suppress its violation, so this "
            f"test proves nothing about --no-exempt: {exempted.stdout}{exempted.stderr}"
        )

        bare = run("--no-exempt")
        assert bare.returncode == 1, "--no-exempt hid a violation it was asked to show"
        assert offender in (bare.stdout + bare.stderr), (
            "--no-exempt exited 1 without naming the suppressed file"
        )
        assert "stale exemption" not in (bare.stdout + bare.stderr), (
            "--no-exempt must report violations, not accuse an empty list of being stale"
        )


#  ------------------------------------------------- the arguments CI passes
#
#  Every fixture above builds `root = <tmp>/packages` and writes exemption keys
#  in that shape, and none combines an exemption with --include-dist. Those two
#  blind spots were the whole bug: the suite reported 22/22 on a tree where the
#  guard's ONLY production invocation — adh's wrapper, `--root
#  <repo>/packages/web/packages --include-dist` — exited 1 in every mode, on 15
#  "stale" exemptions that were nothing of the kind. A green suite that never
#  runs the arguments production runs proves the guard can fail, never that it
#  can pass.


def _wrapper_shaped_tree(tmp: str, dist: "dict[str, str] | None" = None) -> Path:
    """adh's real layout: `<repo>/packages/web/packages/<pkg>/{src,dist}`.

    `mech` commits the same violation the exempted files do; `other` is
    a second mechanism package, so a per-package rule can be told apart from a
    blanket one. Returns the DEEP root adh's wrapper passes."""
    root = make_tree(
        tmp,
        {
            "adh-thing/src/index.ts": "export const a = 1\n",
            "mech/src/index.ts": "import { a } from '@adh-sdk/adh-thing'\n",
        },
        {
            "adh-thing": "@adh-sdk/adh-thing",
            "mech": "@adh-sdk/mech",
            "other": "@adh-sdk/other",
        },
        prefix="web/packages",
    )
    for rel, body in (dist or {}).items():
        f = root / rel
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(body, encoding="utf-8")
    return root


def _run(root: Path, *extra):
    import subprocess

    return subprocess.run(
        [sys.executable,
         str(Path(__file__).resolve().parent / "check_boundaries.py"),
         "--root", str(root), *extra],
        capture_output=True, text=True,
    )


EXEMPT_MECH = "packages/web/packages/mech/src/index.ts"


def test_an_exemption_key_does_not_depend_on_how_deep_the_root_is():
    """The same key, from the shallow root and from the deep one.

    `repo_rel` used to be `path.relative_to(root.parent)`, which is only
    repo-root-relative when --root is the default. Two levels deeper it
    produced `packages/mech/src/index.ts`, matched no exemption, and every
    entry read as stale."""
    with tempfile.TemporaryDirectory() as tmp:
        deep = _wrapper_shaped_tree(tmp)
        shallow = Path(tmp) / "packages"

        deep_run = _run(deep, "--exempt", EXEMPT_MECH)
        assert deep_run.returncode == 0, (
            "the deep root adh's CI passes rejected the exemption written for it: "
            f"{deep_run.stdout}{deep_run.stderr}"
        )
        assert "stale exemption" not in (deep_run.stdout + deep_run.stderr)

        shallow_run = _run(shallow, "--exempt", EXEMPT_MECH)
        assert shallow_run.returncode == 0, (
            "the same exemption stopped matching from the default root: "
            f"{shallow_run.stdout}{shallow_run.stderr}"
        )


def test_an_exemption_covers_the_dist_echo_of_the_module_it_names():
    """tsup externalises workspace deps, so the specifier survives into
    `dist/index.js` — a filename no per-module exemption can name. Without
    dist coverage, --include-dist re-reports every accepted violation."""
    with tempfile.TemporaryDirectory() as tmp:
        root = _wrapper_shaped_tree(tmp, dist={
            "mech/dist/index.js": "import { a } from '@adh-sdk/adh-thing'\n",
        })
        bare = _run(root, "--exempt", EXEMPT_MECH)
        assert bare.returncode == 0, "src-only scan regressed"

        with_dist = _run(root, "--exempt", EXEMPT_MECH, "--include-dist")
        assert with_dist.returncode == 0, (
            "the dist echo of an exempted src module was reported as a fresh "
            f"violation: {with_dist.stdout}{with_dist.stderr}"
        )


def test_dist_coverage_is_per_package_and_per_specifier():
    """The dist rule must not become a blanket amnesty for dist/.

    A specifier no exempted src file imports, and the SAME specifier in a
    package that has no exemption at all, both stay reported — otherwise
    `--include-dist` would be worth less than not scanning dist."""
    with tempfile.TemporaryDirectory() as tmp:
        root = _wrapper_shaped_tree(tmp, dist={
            "mech/dist/index.js":
                "import { a } from '@adh-sdk/adh-thing'\n"
                "import { b } from '@adh-sdk/adh-thing/brand-new'\n",
            "other/dist/index.js": "import { a } from '@adh-sdk/adh-thing'\n",
        })
        run = _run(root, "--exempt", EXEMPT_MECH, "--include-dist")
        assert run.returncode == 1, (
            "an unexempted specifier in dist slipped through: "
            f"{run.stdout}{run.stderr}"
        )
        out = run.stdout + run.stderr
        assert "brand-new" in out, "a novel specifier in an exempt package's dist went unreported"
        assert "other/dist/index.js" in out, "a package with no exemption had its dist forgiven"
        assert "stale exemption" not in out


def test_a_tree_outside_a_checkout_cannot_be_judged():
    """No repo root, no key — so exit 2 (could not check), never 0 or 1.

    Guessing a root is how the original bug produced fifteen confident,
    wrong `stale exemption` lines."""
    with tempfile.TemporaryDirectory() as tmp:
        root = _wrapper_shaped_tree(tmp)
        (Path(tmp) / ".git").rmdir()
        run = _run(root, "--exempt", EXEMPT_MECH)
        assert run.returncode == 2, (
            f"judged an exemption list it had no key for: {run.stdout}{run.stderr}"
        )
        assert "repository root" in (run.stdout + run.stderr)


test_a_stale_exemption_fails_the_guard()
test_no_exempt_reports_what_the_exemption_list_hides()
test_an_exemption_key_does_not_depend_on_how_deep_the_root_is()
test_an_exemption_covers_the_dist_echo_of_the_module_it_names()
test_dist_coverage_is_per_package_and_per_specifier()
test_a_tree_outside_a_checkout_cannot_be_judged()

fails = [(n, g, w) for n, g, w in cases if g != w]
for n, g, w in fails:
    print(f"FAIL {n}: got {g!r} want {w!r}")
print(f"{len(cases) - len(fails)}/{len(cases)} checks passed")
sys.exit(1 if fails else 0)
