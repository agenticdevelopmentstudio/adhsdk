#!/usr/bin/env python3
"""Which features the toolkit has, which ones an app composes, and their
scripting dictionary fragments.

Nothing lists an app's features a second time: the app's composition code is
the list. This module reads it.

- `toolkit_features(sdk_dir)`: every `AppFeature` subclass, direct or
  transitive, declared in the Swift sources under `<sdk_dir>/macOS` (test
  folders skipped), as `{name: path}`.
- `toolkit_factories(sdk_dir, features)`: the toolkit functions that make a
  feature and hand it back (`func settingsCoordinator(...) -> AppCoordinator`),
  as `{function name: {feature}}`.
- `app_features(app_source_dirs, features, factories)`: the features whose
  constructor (`Name(`), or a toolkit factory of which (`.name(`), appears in
  an app's composition sources, sorted.
- `fragments(sdk_dir)`: every `*.sdef-fragment` under `<sdk_dir>/macOS`, split
  into base fragments (no `feature` attribute on the root `<fragment>`) and one
  fragment per feature. Two fragments for one feature, or a fragment naming a
  feature that is not an `AppFeature` subclass, is an error naming the files.
- `suite_apps(kitchen_root)`: the suite's five apps and their composition
  folders.

CLI: `scripting_features.py [--toolkit DIR] [--kitchen DIR] [--app KEY] --json`.
"""
from __future__ import annotations

import argparse
import ast
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT_FEATURE = "AppFeature"
FRAGMENT_SUFFIX = ".sdef-fragment"

# Each app's composition folder, relative to the Kitchen checkout. The
# Kitchen's `Scripts/suite_apps.py` names the apps but not their folders, so the
# folders are kept here and its keys are checked against them.
APP_COMPOSITION_DIRS: dict[str, tuple[str, ...]] = {
    "code": ("App/Sources/App",),
    "notes": ("ADNotes",),
    "terminal": ("ADTerminal",),
    "git": ("AD" "Git",),
    "browser": ("ADWeb",),
}

_SWIFT_KEYWORDS = {"func", "var", "let", "subscript", "init", "deinit", "static", "override", "final", "open", "public"}

_CLASS_DECL = re.compile(
    r"\bclass\s+(?P<name>[A-Za-z_]\w*)\s*"
    r"(?P<generics><[^{}]*?>)?\s*"
    r":\s*(?P<bases>[^{]+?)\s*"
    r"(?:\bwhere\b[^{]*)?\{",
    re.S,
)


class ScriptingFeaturesError(Exception):
    """A fragment or feature problem, with a message naming the file(s)."""


def default_sdk_dir() -> Path:
    """The toolkit's SDK sources, beside this script's `tools/apple`."""
    return Path(__file__).resolve().parents[2] / "packages" / "apple" / "AgenticDeveloperHubSDK"


def default_kitchen_root() -> Path | None:
    """The Kitchen checkout this toolkit sits in as `external/adhsdk`, if any."""
    candidate = Path(__file__).resolve().parents[4]
    return candidate if (candidate / "Scripts" / "suite_apps.py").is_file() else None


def strip_swift_comments_and_strings(text: str) -> str:
    """Swift source with comments and string literals blanked, so a class or a
    constructor named only in a comment or a string is not counted."""
    out: list[str] = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif text.startswith("/*", i):
            depth, i = 1, i + 2
            while i < n and depth:
                if text.startswith("/*", i):
                    depth, i = depth + 1, i + 2
                elif text.startswith("*/", i):
                    depth, i = depth - 1, i + 2
                else:
                    if text[i] == "\n":
                        out.append("\n")
                    i += 1
        elif text.startswith('"""', i):
            j = text.find('"""', i + 3)
            j = n if j < 0 else j + 3
            out.append("\n" * text.count("\n", i, j))
            out.append('""')
            i = j
        elif c == '"':
            j = i + 1
            while j < n and text[j] not in '"\n':
                j += 2 if text[j] == "\\" else 1
            out.append('""')
            i = j + 1
        else:
            out.append(c)
            i += 1
    return "".join(out)


def _swift_files(directory: Path, skip_tests: bool):
    for path in sorted(directory.rglob("*.swift")):
        if skip_tests and any(part == "Tests" or part.endswith("Tests") for part in path.relative_to(directory).parts[:-1]):
            continue
        yield path


def _split_bases(bases: str) -> list[str]:
    """`Base<T>, Proto, Module.Other` -> `["Base", "Proto", "Other"]`."""
    parts, depth, current = [], 0, []
    for ch in bases:
        if ch == "<":
            depth += 1
        elif ch == ">":
            depth -= 1
        elif ch == "," and depth == 0:
            parts.append("".join(current))
            current = []
            continue
        if depth == 0 and ch not in "<>":
            current.append(ch)
    parts.append("".join(current))
    names = []
    for part in parts:
        part = part.strip()
        match = re.match(r"[A-Za-z_][\w.]*", part)
        if match:
            names.append(match.group(0).split(".")[-1])
    return names


def class_declarations(text: str) -> dict[str, list[str]]:
    """`{class name: [base names]}` for every class declared with an
    inheritance clause in one Swift source."""
    found: dict[str, list[str]] = {}
    for match in _CLASS_DECL.finditer(strip_swift_comments_and_strings(text)):
        name = match.group("name")
        if name in _SWIFT_KEYWORDS:
            continue
        found.setdefault(name, _split_bases(match.group("bases")))
    return found


def toolkit_features(sdk_dir: Path) -> dict[str, str]:
    """Every `AppFeature` subclass, direct or transitive, under
    `<sdk_dir>/macOS`, as `{name: path of its declaration}`."""
    macos = Path(sdk_dir) / "macOS"
    if not macos.is_dir():
        raise ScriptingFeaturesError(f"{macos}: no such folder (expected the toolkit's macOS sources)")
    declared: dict[str, tuple[list[str], Path]] = {}
    for path in _swift_files(macos, skip_tests=True):
        for name, bases in class_declarations(path.read_text(encoding="utf-8", errors="replace")).items():
            declared.setdefault(name, (bases, path))
    features: set[str] = set()
    changed = True
    while changed:
        changed = False
        for name, (bases, _) in declared.items():
            if name not in features and name != ROOT_FEATURE and any(b == ROOT_FEATURE or b in features for b in bases):
                features.add(name)
                changed = True
    return {name: str(declared[name][1]) for name in sorted(features)}


_FUNC_DECL = re.compile(r"\bfunc\s+(?P<name>[A-Za-z_]\w*)\s*(?:<[^(){}]*>)?\s*\(")
_RETURN = re.compile(r"\s*(?:async\s+)?(?:(?:re)?throws(?:\s*\([^)]*\))?\s+)?->\s*(?P<type>[A-Za-z_][\w.]*)(?P<optional>\s*[?!])?")


def _function_returns(text: str):
    """`(name, return type's last component or None)` for every `func` in
    one comment- and string-stripped Swift source. The parameter list is
    skipped by matching its parentheses, so a closure parameter's `->` is
    never taken for the function's; an optional return counts as none (a
    lookup, not a factory)."""
    for match in _FUNC_DECL.finditer(text):
        depth, i = 1, match.end()
        while i < len(text) and depth:
            depth += {"(": 1, ")": -1}.get(text[i], 0)
            i += 1
        returned = _RETURN.match(text, i)
        if returned is None or returned.group("optional"):
            yield match.group("name"), None
        else:
            yield match.group("name"), returned.group("type").split(".")[-1]


def toolkit_factories(sdk_dir: Path, features) -> dict[str, set[str]]:
    """`{function name: {feature}}` for every toolkit function under
    `<sdk_dir>/macOS` (tests skipped) that returns a feature, not optional
    (`ApplicationSuiteMembership.settingsCoordinator(...) ->
    ComposableSettings.AppCoordinator`): an app calling it composes that
    feature as surely as one calling the constructor. A name declared
    anywhere else returning something else (or nothing), or another feature,
    is ambiguous and left out, so an unrelated call of the same name
    composes nothing: one call composes one feature, as on the app's side."""
    macos = Path(sdk_dir) / "macOS"
    if not features or not macos.is_dir():
        return {}
    returns: dict[str, set[str | None]] = {}
    for path in _swift_files(macos, skip_tests=True):
        text = strip_swift_comments_and_strings(path.read_text(encoding="utf-8", errors="replace"))
        for name, returned in _function_returns(text):
            returns.setdefault(name, set()).add(returned if returned in features else None)
    return {name: set(found) for name, found in sorted(returns.items())
            if None not in found and len(found) == 1}


def app_features(app_source_dirs, features, factories=None) -> list[str]:
    """The features (names from `features`) whose constructor call `Name(`
    appears in any `.swift` file under `app_source_dirs`, sorted. A qualified
    call (`ComposableSettings.AppCoordinator(`) and `Name.init(` count too,
    and so does a call to an app class that subclasses a feature, directly
    or through other app classes: it composes the toolkit feature it
    descends from. So does a method call `.name(` of a toolkit factory in
    `factories` (`toolkit_factories`): `suite.settingsCoordinator(` composes
    `AppCoordinator`, unless the app declares a function of that name of its
    own that returns anything else (or nothing), the rule `toolkit_factories`
    applies to the toolkit's: such a call may be the app's own, so the name
    is ambiguous and composes nothing."""
    if not features:
        return []
    texts: list[str] = []
    for directory in app_source_dirs:
        directory = Path(directory)
        if not directory.is_dir():
            raise ScriptingFeaturesError(f"{directory}: no such folder (app composition sources)")
        for path in _swift_files(directory, skip_tests=False):
            texts.append(strip_swift_comments_and_strings(path.read_text(encoding="utf-8", errors="replace")))
    app_classes: dict[str, list[str]] = {}
    for text in texts:
        for name, bases in class_declarations(text).items():
            app_classes.setdefault(name, bases)
    # Each name a call can compose, to the toolkit features it stands for.
    composes: dict[str, set[str]] = {name: {name} for name in features}
    changed = True
    while changed:
        changed = False
        for name, bases in app_classes.items():
            if name in features:
                continue
            found = set().union(*(composes.get(base, set()) for base in bases))
            if found - composes.get(name, set()):
                composes[name] = composes.get(name, set()) | found
                changed = True
    names = sorted(composes)
    pattern = re.compile(r"(?<!\w)(" + "|".join(map(re.escape, names)) + r")\s*(?:\.init\s*)?\(")
    used: set[str] = set()
    for text in texts:
        for name in pattern.findall(text):
            used |= composes[name]
    if factories:
        app_returns: dict[str, set[str | None]] = {}
        for text in texts:
            for name, returned in _function_returns(text):
                app_returns.setdefault(name, set()).add(returned)
        factories = {
            name: found for name, found in factories.items()
            if not (app_returns.get(name, set()) - found)
        }
    if factories:
        factory_call = re.compile(r"\.\s*(" + "|".join(map(re.escape, sorted(factories))) + r")\s*\(")
        for text in texts:
            for name in factory_call.findall(text):
                used |= factories[name]
    return sorted(used)


def fragment_feature(path: Path) -> str | None:
    """The root `<fragment>`'s `feature` attribute, or None for a base
    fragment. A malformed file or another root is an error naming it."""
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as error:
        raise ScriptingFeaturesError(f"{path}: malformed fragment: {error}") from None
    except OSError as error:
        raise ScriptingFeaturesError(f"{path}: cannot read fragment: {error.strerror or error}") from None
    if root.tag != "fragment":
        raise ScriptingFeaturesError(f"{path}: root element is <{root.tag}>, not <fragment>")
    feature = root.get("feature")
    return feature.strip() if feature is not None and feature.strip() else None


def fragments(sdk_dir: Path, features: dict[str, str] | None = None) -> dict:
    """`{"base": [paths], "by_feature": {feature: path}}` for every
    `*.sdef-fragment` under `<sdk_dir>/macOS`."""
    macos = Path(sdk_dir) / "macOS"
    if features is None:
        features = toolkit_features(sdk_dir)
    base: list[str] = []
    by_feature: dict[str, str] = {}
    for path in sorted(macos.rglob("*" + FRAGMENT_SUFFIX)):
        if any(part == "Tests" for part in path.relative_to(macos).parts[:-1]):
            continue
        feature = fragment_feature(path)
        if feature is None:
            base.append(str(path))
            continue
        if feature not in features:
            raise ScriptingFeaturesError(
                f"{path}: fragment names feature {feature!r}, which is not an AppFeature subclass in the toolkit"
            )
        if feature in by_feature:
            raise ScriptingFeaturesError(
                f"feature {feature!r} has two fragments: {by_feature[feature]} and {path}"
            )
        by_feature[feature] = str(path)
    return {"base": base, "by_feature": dict(sorted(by_feature.items()))}


def _suite_apps_keys(kitchen_root: Path) -> list[str] | None:
    """The keys `Scripts/suite_apps.py` declares (`SuiteApp("key", ...)`), read
    without importing it, or None when the file is absent. An app declared
    with `composes_scripting=False` (ADEmail, which ships its own hand-written
    dictionary) composes nothing from the fragments, so it is left out."""
    table = Path(kitchen_root) / "Scripts" / "suite_apps.py"
    if not table.is_file():
        return None
    keys = []
    for node in ast.walk(ast.parse(table.read_text(encoding="utf-8"))):
        if (isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id == "SuiteApp"
                and node.args and isinstance(node.args[0], ast.Constant) and isinstance(node.args[0].value, str)):
            if any(kw.arg == "composes_scripting" and isinstance(kw.value, ast.Constant) and kw.value.value is False
                   for kw in node.keywords):
                continue
            keys.append(node.args[0].value)
    return keys


def suite_apps(kitchen_root: Path) -> dict[str, list[Path]]:
    """`{key: [composition folders]}` for the suite's apps, in the suite's
    order. When the Kitchen's `Scripts/suite_apps.py` exists its keys must be
    exactly the ones this module knows folders for."""
    kitchen_root = Path(kitchen_root)
    keys = _suite_apps_keys(kitchen_root)
    if keys is not None and set(keys) != set(APP_COMPOSITION_DIRS):
        raise ScriptingFeaturesError(
            f"{kitchen_root / 'Scripts' / 'suite_apps.py'} names apps {sorted(keys)}, but scripting_features.py "
            f"knows composition folders for {sorted(APP_COMPOSITION_DIRS)}"
        )
    order = keys if keys is not None else list(APP_COMPOSITION_DIRS)
    return {key: [kitchen_root / d for d in APP_COMPOSITION_DIRS[key]] for key in order}


def app_source_dirs(kitchen_root: Path, key: str) -> list[Path]:
    """One app's composition folders; an unknown key is an error naming the
    valid ones."""
    apps = suite_apps(kitchen_root)
    if key not in apps:
        raise ScriptingFeaturesError(f"unknown app {key!r}; valid apps: {', '.join(apps)}")
    return apps[key]


def report(sdk_dir: Path, kitchen_root: Path | None, only_app: str | None) -> dict:
    features = toolkit_features(sdk_dir)
    factories = toolkit_factories(sdk_dir, features)
    frags = fragments(sdk_dir, features)
    result: dict = {
        "toolkit": str(sdk_dir),
        "features": features,
        "fragments": frags,
    }
    if kitchen_root is not None:
        apps = suite_apps(kitchen_root)
        if only_app is not None:
            apps = {only_app: app_source_dirs(kitchen_root, only_app)}
        result["apps"] = {}
        for key, dirs in apps.items():
            used = app_features(dirs, features, factories)
            result["apps"][key] = {
                "sources": [str(d) for d in dirs],
                "features": used,
                "fragments": frags["base"] + [frags["by_feature"][f] for f in used if f in frags["by_feature"]],
                "features_without_fragment": [f for f in used if f not in frags["by_feature"]],
            }
    elif only_app is not None:
        raise ScriptingFeaturesError("--app needs a Kitchen checkout (--kitchen)")
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--toolkit", type=Path, default=None, help="the SDK folder (default: beside this script)")
    parser.add_argument("--kitchen", type=Path, default=None, help="the Kitchen checkout (default: the one around this toolkit)")
    parser.add_argument("--app", default=None, help="report only this app (a Scripts/suite_apps.py key)")
    parser.add_argument("--json", action="store_true", help="print the report as JSON")
    args = parser.parse_args(argv)
    sdk_dir = args.toolkit or default_sdk_dir()
    kitchen = args.kitchen or default_kitchen_root()
    try:
        result = report(sdk_dir, kitchen, args.app)
    except ScriptingFeaturesError as error:
        print(f"scripting_features: {error}", file=sys.stderr)
        return 1
    if args.json:
        print(json.dumps(result, indent=2, sort_keys=False))
    else:
        print(f"{len(result['features'])} features in {sdk_dir}")
        for name, path in result["features"].items():
            print(f"  {name}  {path}")
        print(f"{len(result['fragments']['base'])} base fragments, {len(result['fragments']['by_feature'])} feature fragments")
        for key, info in result.get("apps", {}).items():
            print(f"{key}: {', '.join(info['features']) or '(none)'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
