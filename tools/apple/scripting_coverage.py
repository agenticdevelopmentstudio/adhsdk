#!/usr/bin/env python3
"""Which features each app composes, and which of them are not yet scriptable.

For every app the check reports:

- `features`: the toolkit features the app constructs (`scripting_features.app_features`).
- `missing`: `[{"feature": name, "gaps": [...]}]`, each feature once with all of
  its gaps: `no_fragment` (no `*.sdef-fragment` names it) and `no_registration`
  (its Swift, the file declaring the class and every `extension <Name>` under
  the toolkit's macOS folder, has neither an `override func registerScripting(with`
  nor a non-empty `scriptingKeys` assignment or insert; a feature that inherits
  from a feature that registers counts as registering).
- `app_scripting_code`: `[{"file", "line", "what"}]` for scripting code in the
  app's own sources (its composition folders and its whole source tree):
  `NSScriptCommand`-family subclasses, `valueIn...WithUniqueID`/`WithName`,
  `insertIn...`, `removeFrom...AtIndex` methods, an `extension NSApplication`
  with `@objc` members, and `value(forUndefinedKey:)`,
  `setValue(_:forUndefinedKey:)`, `delegateHandlesKey` or
  `value(withUniqueID:...)` implementations. Scripting belongs in the toolkit.

The output is `{"ok", "apps", "summary"}` (and `"grew"` with `--baseline`).
Exit 0 when every app is clean, 1 when any app has a missing feature or
scripting code of its own, or when a missing list gained a feature since the
baseline, 2 on a usage error (an unknown app key names the valid ones).

CLI: `scripting_coverage.py [--toolkit SDK] (--kitchen CHECKOUT [--app KEY]... |
--app-sources DIR... --name LABEL) [--json] [--baseline PREVIOUS.json]`.
`--kitchen` defaults to the Kitchen checkout above the working directory (the
folder holding `Scripts/suite_apps.py`), then the one around this toolkit.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scripting_features as sf  # noqa: E402

GAP_NO_FRAGMENT = "no_fragment"
GAP_NO_REGISTRATION = "no_registration"

# Each app's whole source tree, relative to the Kitchen checkout, where it is
# wider than its composition folders (`scripting_features.APP_COMPOSITION_DIRS`).
APP_SOURCE_TREES: dict[str, tuple[str, ...]] = {
    "code": ("App/Sources",),
}

_REGISTER_OVERRIDE = re.compile(r"\boverride\b[^\n{]*\bfunc\s+registerScripting\s*\(\s*with\b")
_SCRIPTING_KEYS_INSERT = re.compile(r"\bscriptingKeys\s*(?:\.\s*(?:insert|formUnion|update)\s*\(|\+=)")
_SCRIPTING_KEYS_ASSIGN = re.compile(r"\bscriptingKeys\s*=\s*\[\s*([^\]\s])")
_SCRIPTING_KEYS_SET_LITERAL = re.compile(r"\bscriptingKeys\s*=\s*Set\s*(?:<[^>]*>)?\s*\(\s*\[\s*([^\]\s])")
# A `ScriptWindow` that names a `visibleKey:` registers its `<window> visible`
# application property: `ScriptingRouter` serves it for the feature.
_VISIBLE_KEY_ARGUMENT = re.compile(r"\bvisibleKey\s*:\s*[^\s,)]")

SCRIPT_COMMAND_BASES = (
    "NSScriptCommand", "NSCreateCommand", "NSDeleteCommand", "NSCloneCommand", "NSMoveCommand",
    "MainActorScriptCommand",
)
_COMMAND_SUBCLASS = re.compile(
    r"\bclass\s+(?P<name>[A-Za-z_]\w*)\s*(?:<[^{}]*?>)?\s*:\s*(?:[A-Za-z_]\w*\.)?"
    r"(?P<base>" + "|".join(SCRIPT_COMMAND_BASES) + r")\b"
)
_ELEMENT_METHOD = re.compile(
    r"\bfunc\s+(?P<name>valueIn\w+WithUniqueID|valueIn\w+WithName|insertIn\w+|removeFrom\w+AtIndex)\b"
)
_KVC_METHODS = (
    (re.compile(r"\bfunc\s+value\s*\(\s*forUndefinedKey\b"), "value(forUndefinedKey:)"),
    (re.compile(r"\bfunc\s+setValue\s*\(\s*_\s+\w+\s*:[^)]*\bforUndefinedKey\b"), "setValue(_:forUndefinedKey:)"),
    (re.compile(r"\bfunc\s+\w+\s*\([^)]*\bdelegateHandlesKey\b"), "delegateHandlesKey"),
    (re.compile(r"\bfunc\s+value\s*\(\s*withUniqueID\b"), "value(withUniqueID:)"),
)
_NSAPP_EXTENSION = re.compile(r"\bextension\s+NSApplication\b[^{]*\{")


class CoverageError(Exception):
    """A usage problem: an unknown app, a missing folder, an unreadable baseline."""


def _line_of(text: str, offset: int) -> int:
    return text.count("\n", 0, offset) + 1


def _matching_brace(text: str, open_index: int) -> int:
    depth = 0
    for i in range(open_index, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return i
    return len(text)


def scripting_code_in(text: str) -> list[tuple[int, str]]:
    """`[(line, what)]` for the scripting code in one Swift source."""
    code = sf.strip_swift_comments_and_strings(text)
    found: list[tuple[int, str]] = []
    for match in _COMMAND_SUBCLASS.finditer(code):
        found.append((_line_of(code, match.start()), f"{match.group('base')} subclass {match.group('name')}"))
    for match in _ELEMENT_METHOD.finditer(code):
        found.append((_line_of(code, match.start()), f"element accessor {match.group('name')}"))
    for pattern, what in _KVC_METHODS:
        for match in pattern.finditer(code):
            found.append((_line_of(code, match.start()), f"implements {what}"))
    for match in _NSAPP_EXTENSION.finditer(code):
        body = code[match.end():_matching_brace(code, match.end() - 1)]
        if "@objc" in body:
            found.append((_line_of(code, match.start()), "extension NSApplication with @objc members"))
    return sorted(found)


def app_scripting_code(source_dirs, relative_to: Path) -> list[dict]:
    """Every file under `source_dirs` (each read once) carrying scripting code,
    as `{"file": path relative to relative_to, "line", "what"}`."""
    seen: set[Path] = set()
    results: list[dict] = []
    for directory in source_dirs:
        directory = Path(directory)
        if not directory.is_dir():
            raise CoverageError(f"{directory}: no such folder (app sources)")
        for path in sorted(directory.rglob("*.swift")):
            resolved = path.resolve()
            if resolved in seen:
                continue
            seen.add(resolved)
            for line, what in scripting_code_in(path.read_text(encoding="utf-8", errors="replace")):
                try:
                    rel = path.resolve().relative_to(Path(relative_to).resolve())
                except ValueError:
                    rel = path
                results.append({"file": str(rel), "line": line, "what": what})
    return results


def _registers_in(text: str) -> bool:
    code = sf.strip_swift_comments_and_strings(text)
    return bool(
        _REGISTER_OVERRIDE.search(code)
        or _SCRIPTING_KEYS_INSERT.search(code)
        or _SCRIPTING_KEYS_ASSIGN.search(code)
        or _SCRIPTING_KEYS_SET_LITERAL.search(code)
        or _VISIBLE_KEY_ARGUMENT.search(code)
    )


def registering_features(sdk_dir: Path, features: dict[str, str]) -> set[str]:
    """The features (from `toolkit_features`) whose own Swift registers
    scripting, or that inherit from one that does."""
    macos = Path(sdk_dir) / "macOS"
    texts: dict[Path, str] = {}
    bases: dict[str, list[str]] = {}
    for path in sorted(macos.rglob("*.swift")):
        if any(part == "Tests" or part.endswith("Tests") for part in path.relative_to(macos).parts[:-1]):
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        texts[path] = text
        for name, names in sf.class_declarations(text).items():
            bases.setdefault(name, names)
    own: set[str] = set()
    for name, declaring in features.items():
        extension = re.compile(r"\bextension\s+(?:[A-Za-z_]\w*\.)*" + re.escape(name) + r"\b")
        files = [Path(declaring)] + [
            p for p, t in texts.items()
            if p != Path(declaring) and extension.search(sf.strip_swift_comments_and_strings(t))
        ]
        if any(_registers_in(texts.get(p) or p.read_text(encoding="utf-8", errors="replace")) for p in files):
            own.add(name)
    registering = set(own)
    changed = True
    while changed:
        changed = False
        for name in features:
            if name not in registering and any(b in registering for b in bases.get(name, [])):
                registering.add(name)
                changed = True
    return registering


def find_kitchen_root(start: Path) -> Path | None:
    """The nearest folder at or above `start` holding `Scripts/suite_apps.py`,
    else the Kitchen around this toolkit."""
    start = Path(start).resolve()
    for candidate in (start, *start.parents):
        if (candidate / "Scripts" / "suite_apps.py").is_file():
            return candidate
    return sf.default_kitchen_root()


def plan_kitchen_apps(kitchen_root: Path, keys: list[str] | None) -> dict[str, dict]:
    """`{key: {"composition": [dirs], "tree": [dirs], "root": kitchen}}`;
    an unknown key is a CoverageError naming the valid keys."""
    try:
        apps = sf.suite_apps(kitchen_root)
    except sf.ScriptingFeaturesError as error:
        raise CoverageError(str(error)) from None
    if keys:
        unknown = [k for k in keys if k not in apps]
        if unknown:
            raise CoverageError(f"unknown app {', '.join(map(repr, unknown))}; valid apps: {', '.join(apps)}")
        apps = {k: apps[k] for k in dict.fromkeys(keys)}
    plan = {}
    for key, composition in apps.items():
        tree = [Path(kitchen_root) / d for d in APP_SOURCE_TREES.get(key, ())] or list(composition)
        plan[key] = {"composition": list(composition), "tree": tree, "root": Path(kitchen_root)}
    return plan


def coverage(sdk_dir: Path, plan: dict[str, dict]) -> dict:
    """The check's result for the apps in `plan` (see `plan_kitchen_apps`)."""
    try:
        features = sf.toolkit_features(sdk_dir)
        frags = sf.fragments(sdk_dir, features)
        factories = sf.toolkit_factories(sdk_dir, features)
    except sf.ScriptingFeaturesError as error:
        raise CoverageError(str(error)) from None
    registering = registering_features(sdk_dir, features)
    apps: dict[str, dict] = {}
    summary: dict[str, dict] = {}
    for key, info in plan.items():
        try:
            used = sf.app_features(info["composition"], features, factories)
        except sf.ScriptingFeaturesError as error:
            raise CoverageError(str(error)) from None
        missing = []
        for name in used:
            gaps = []
            if name not in frags["by_feature"]:
                gaps.append(GAP_NO_FRAGMENT)
            if name not in registering:
                gaps.append(GAP_NO_REGISTRATION)
            if gaps:
                missing.append({"feature": name, "gaps": gaps})
        code = app_scripting_code(list(info["composition"]) + list(info["tree"]), info["root"])
        apps[key] = {"features": used, "missing": missing, "app_scripting_code": code}
        summary[key] = {"features": len(used), "missing": len(missing), "app_scripting_code": len(code)}
    ok = all(not a["missing"] and not a["app_scripting_code"] for a in apps.values())
    return {"ok": ok, "apps": apps, "summary": summary}


def grown(result: dict, baseline: dict) -> dict[str, list[str]]:
    """`{app: [features]}` missing now but not in the baseline's missing list.
    An app the baseline does not name has nothing to compare with."""
    grew: dict[str, list[str]] = {}
    for key, info in result["apps"].items():
        before = baseline.get("apps", {}).get(key)
        if before is None:
            continue
        old = {m["feature"] for m in before.get("missing", [])}
        new = sorted(m["feature"] for m in info["missing"] if m["feature"] not in old)
        if new:
            grew[key] = new
    return grew


def load_baseline(path: Path) -> dict:
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except OSError as error:
        raise CoverageError(f"{path}: cannot read baseline: {error.strerror or error}") from None
    except json.JSONDecodeError as error:
        raise CoverageError(f"{path}: baseline is not JSON: {error}") from None
    if not isinstance(data, dict) or not isinstance(data.get("apps"), dict):
        raise CoverageError(f"{path}: baseline has no \"apps\" object")
    return data


def human(result: dict) -> str:
    lines = []
    for key, info in result["apps"].items():
        s = result["summary"][key]
        lines.append(f"{key}: {s['features']} features, {s['missing']} missing, "
                     f"{s['app_scripting_code']} app scripting code")
        for m in info["missing"]:
            lines.append(f"  missing {m['feature']}: {', '.join(m['gaps'])}")
        for c in info["app_scripting_code"]:
            lines.append(f"  app code {c['file']}:{c['line']}: {c['what']}")
    for key, names in result.get("grew", {}).items():
        lines.append(f"{key}: missing list grew since the baseline: {', '.join(names)}")
    lines.append("ok" if result["ok"] and not result.get("grew") else "not ok")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--toolkit", type=Path, default=None, help="the SDK folder (default: beside this script)")
    parser.add_argument("--kitchen", type=Path, default=None, help="the Kitchen checkout (default: found above cwd)")
    parser.add_argument("--app", action="append", default=None, help="check only this app (repeatable)")
    parser.add_argument("--app-sources", nargs="+", type=Path, default=None, help="one app's source folders")
    parser.add_argument("--name", default=None, help="the label for --app-sources")
    parser.add_argument("--json", action="store_true", help="print the result as JSON")
    parser.add_argument("--baseline", type=Path, default=None, help="a previous --json output to compare with")
    args = parser.parse_args(argv)
    sdk_dir = args.toolkit or sf.default_sdk_dir()
    try:
        if args.app_sources is not None:
            if args.kitchen is not None or args.app:
                raise CoverageError("--app-sources cannot be combined with --kitchen or --app")
            if not args.name:
                raise CoverageError("--app-sources needs --name")
            relative_to = Path(args.app_sources[0]).resolve().parent
            plan = {args.name: {"composition": args.app_sources, "tree": [], "root": relative_to}}
        else:
            kitchen = args.kitchen or find_kitchen_root(Path.cwd())
            if kitchen is None:
                raise CoverageError("no Kitchen checkout found; pass --kitchen or --app-sources")
            plan = plan_kitchen_apps(kitchen, args.app)
        result = coverage(sdk_dir, plan)
        if args.baseline is not None:
            result["grew"] = grown(result, load_baseline(args.baseline))
    except CoverageError as error:
        print(f"scripting_coverage: {error}", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2) if args.json else human(result))
    return 0 if result["ok"] and not result.get("grew") else 1


if __name__ == "__main__":
    sys.exit(main())
