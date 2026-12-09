#!/usr/bin/env python3
"""Tests for scripting_coverage.py: the features each app composes, the ones
missing a fragment or a registration, scripting code in an app's own sources,
the JSON shape, unknown apps and the baseline.

Run: python3 -m unittest tools/apple/scripting_coverage_test.py
"""
from __future__ import annotations

import io
import json
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import scripting_coverage as sc  # noqa: E402

SCRIPT = HERE / "scripting_coverage.py"

SUITE_APPS = '''\
class SuiteApp:
    def __init__(self, *args, **kwargs):
        pass

APPS = (
    SuiteApp("kitchen", "App", "ADKitchen", "id.kitchen", "adkitchen"),
    SuiteApp("notes", "ADNotes", "ADNotes", "id.notes", "adnotes"),
    SuiteApp("terminal", "ADTerminal", "ADTerminal", "id.terminal", "adterminal"),
    SuiteApp("git", "ADGit", "ADGit", "id.git", "adgit"),
    SuiteApp("browser", "ADBrowser", "ADBrowser", "id.browser", "adbrowser"),
)
'''


def write(path: Path, text: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


class Fixture(unittest.TestCase):
    """A toolkit with four features:

    - `FullFeature`: a fragment and `override func registerScripting(with:)`.
    - `KeysFeature`: a fragment and `scriptingKeys.insert` in an extension in
      another file.
    - `NoFragmentFeature`: registers (non-empty `scriptingKeys = [...]`), no fragment.
    - `BareFeature`: neither (its `scriptingKeys` assignment is empty).
    - `NoRegistrationFeature`: a fragment, no registration.

    And a Kitchen checkout whose five apps construct some of them.
    """

    def setUp(self):
        self._temp = tempfile.TemporaryDirectory(prefix="scripting_coverage_test_")
        self.root = Path(self._temp.name)
        self.sdk = self.root / "SDK"
        macos = self.sdk / "macOS"
        write(macos / "UI/AppShell/AppFeature.swift",
              "@MainActor\nopen class AppFeature {\n    public var scriptingKeys = Set<String>()\n"
              "    open func registerScripting(with router: ScriptingRouter) {}\n}\n")
        write(macos / "Features/Full/FullFeature.swift",
              "public final class FullFeature: AppFeature {\n"
              "    override public func registerScripting(with router: ScriptingRouter) {}\n}\n")
        write(macos / "Features/Full/full.sdef-fragment", '<fragment feature="FullFeature"/>\n')
        write(macos / "Features/Keys/KeysFeature.swift", "public final class KeysFeature: AppFeature {\n}\n")
        write(macos / "Features/Keys/KeysFeature+Scripting.swift",
              "extension KeysFeature {\n    func setUp() { scriptingKeys.insert(\"keysVisible\") }\n}\n")
        write(macos / "Features/Keys/keys.sdef-fragment", '<fragment feature="KeysFeature"/>\n')
        write(macos / "Features/NoFragment/NoFragmentFeature.swift",
              "public final class NoFragmentFeature: AppFeature {\n"
              "    override init() { super.init(); scriptingKeys = [\"thing\"] }\n}\n")
        write(macos / "Features/Bare/BareFeature.swift",
              "public final class BareFeature: AppFeature {\n"
              "    // override func registerScripting(with router: ScriptingRouter) {}\n"
              "    override init() { super.init(); scriptingKeys = [] }\n}\n")
        write(macos / "Features/NoReg/NoRegistrationFeature.swift",
              "public final class NoRegistrationFeature: AppFeature {\n}\n")
        write(macos / "Features/NoReg/noreg.sdef-fragment", '<fragment feature="NoRegistrationFeature"/>\n')
        write(macos / "base.sdef-fragment", "<fragment/>\n")

        self.kitchen = self.root / "Kitchen"
        write(self.kitchen / "Scripts/suite_apps.py", SUITE_APPS)
        write(self.kitchen / "App/Sources/App/Features.swift",
              "let a = FullFeature()\nlet b = KeysFeature()\nlet c = NoFragmentFeature()\n")
        write(self.kitchen / "ADNotes/ADNotesFeatures.swift", "let a = FullFeature()\n")
        write(self.kitchen / "ADTerminal/ADTerminalFeatures.swift", "let a = BareFeature()\n")
        write(self.kitchen / "ADGit/ADGitFeatures.swift", "let a = NoRegistrationFeature()\nlet b = KeysFeature()\n")
        write(self.kitchen / "ADBrowser/ADBrowserFeatures.swift", "let a = KeysFeature()\n")

    def tearDown(self):
        self._temp.cleanup()

    def run_cli(self, *args: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = sc.main(["--toolkit", str(self.sdk), *args])
        return code, out.getvalue(), err.getvalue()

    def result(self, *args: str) -> tuple[int, dict]:
        code, out, _ = self.run_cli("--kitchen", str(self.kitchen), "--json", *args)
        return code, json.loads(out)

    @staticmethod
    def missing(result: dict, app: str) -> dict[str, list[str]]:
        return {m["feature"]: m["gaps"] for m in result["apps"][app]["missing"]}


class ScriptingCoverageTests(Fixture):
    def test_check_is_python_under_tools_apple(self):
        self.assertEqual(SCRIPT.parent.name, "apple")
        self.assertEqual(SCRIPT.parent.parent.name, "tools")
        self.assertTrue(SCRIPT.read_text(encoding="utf-8").startswith("#!/usr/bin/env python3"))
        help_run = subprocess.run([sys.executable, str(SCRIPT), "--help"], capture_output=True, text=True)
        self.assertEqual(help_run.returncode, 0, help_run.stderr)

    def test_lists_features_per_app(self):
        _, result = self.result()
        self.assertEqual(list(result["apps"]), ["kitchen", "notes", "terminal", "git", "browser"])
        self.assertEqual(result["apps"]["kitchen"]["features"], ["FullFeature", "KeysFeature", "NoFragmentFeature"])
        self.assertEqual(result["apps"]["notes"]["features"], ["FullFeature"])
        self.assertEqual(result["apps"]["terminal"]["features"], ["BareFeature"])
        self.assertEqual(result["apps"]["git"]["features"], ["KeysFeature", "NoRegistrationFeature"])
        self.assertEqual(result["apps"]["browser"]["features"], ["KeysFeature"])
        _, only = self.result("--app", "git", "--app", "notes")
        self.assertEqual(list(only["apps"]), ["git", "notes"])
        code, out, _ = self.run_cli("--app-sources", str(self.kitchen / "ADNotes"), "--name", "solo", "--json")
        self.assertEqual(json.loads(out)["apps"]["solo"]["features"], ["FullFeature"])
        self.assertEqual(code, 0)

    def test_missing_fragment(self):
        code, result = self.result()
        self.assertEqual(code, 1)
        self.assertFalse(result["ok"])
        self.assertEqual(self.missing(result, "kitchen"), {"NoFragmentFeature": ["no_fragment"]})
        self.assertEqual(self.missing(result, "notes"), {})
        self.assertEqual(self.missing(result, "browser"), {})

    def test_missing_registration(self):
        _, result = self.result()
        self.assertEqual(self.missing(result, "git"), {"NoRegistrationFeature": ["no_registration"]})
        # A registration in an `extension` in another file counts.
        self.assertNotIn("KeysFeature", self.missing(result, "git"))

    def test_missing_registration_inherited(self):
        write(self.sdk / "macOS/Features/Full/SubFull.swift", "final class SubFullFeature: FullFeature {}\n")
        write(self.sdk / "macOS/Features/Full/subfull.sdef-fragment", '<fragment feature="SubFullFeature"/>\n')
        write(self.kitchen / "ADNotes/ADNotesFeatures.swift", "let a = SubFullFeature()\n")
        _, result = self.result("--app", "notes")
        self.assertEqual(self.missing(result, "notes"), {})

    def test_visible_key_window_counts_as_registration(self):
        # A feature whose `ScriptWindow` names a `visibleKey:` registers its
        # `<window> visible` property through `ScriptingRouter`.
        write(self.sdk / "macOS/Features/NoReg/NoRegistrationFeature.swift",
              "public final class NoRegistrationFeature: AppFeature {\n"
              "    override var scriptWindows: [ScriptWindow] {\n"
              "        [.single(\"w\", controller: { nil }, present: {}, visibleKey: Self.key)]\n    }\n}\n")
        _, result = self.result("--app", "git")
        self.assertEqual(self.missing(result, "git"), {})
        # One in a comment is not.
        write(self.sdk / "macOS/Features/NoReg/NoRegistrationFeature.swift",
              "public final class NoRegistrationFeature: AppFeature {\n"
              "    // .single(\"w\", visibleKey: Self.key)\n}\n")
        _, result = self.result("--app", "git")
        self.assertEqual(self.missing(result, "git"), {"NoRegistrationFeature": ["no_registration"]})

    def test_both_gaps_named_once(self):
        _, result = self.result()
        missing = result["apps"]["terminal"]["missing"]
        self.assertEqual(missing, [{"feature": "BareFeature", "gaps": ["no_fragment", "no_registration"]}])
        code, out, _ = self.run_cli("--kitchen", str(self.kitchen), "--app", "terminal")
        self.assertEqual(code, 1)
        self.assertEqual(out.count("BareFeature"), 1)
        self.assertIn("no_fragment, no_registration", out)

    def test_app_scripting_code_named(self):
        write(self.kitchen / "App/Sources/Scripting/Bridge.swift",
              "import AppKit\n\nextension NSApplication {\n"
              "    @objc func valueInProjectsWithUniqueID(_ id: Any) -> Any? { nil }\n}\n")
        write(self.kitchen / "App/Sources/App/AppDelegate.swift",
              "final class AppDelegate: NSObject {\n"
              "    override func value(forUndefinedKey key: String) -> Any? { nil }\n"
              "    func application(_ sender: NSApplication, delegateHandlesKey key: String) -> Bool { true }\n}\n")
        write(self.kitchen / "ADNotes/Commands.swift",
              "// class Commented: NSScriptCommand {}\nfinal class OpenCommand: NSScriptCommand {}\n")
        code, result = self.result()
        self.assertEqual(code, 1)
        kitchen = result["apps"]["kitchen"]["app_scripting_code"]
        found = {(c["file"], c["line"]) for c in kitchen}
        self.assertIn(("App/Sources/Scripting/Bridge.swift", 3), found)
        self.assertIn(("App/Sources/Scripting/Bridge.swift", 4), found)
        self.assertIn(("App/Sources/App/AppDelegate.swift", 2), found)
        self.assertIn(("App/Sources/App/AppDelegate.swift", 3), found)
        # A file under both the composition folder and the source tree is read once.
        self.assertEqual(len(kitchen), len(found))
        notes = result["apps"]["notes"]["app_scripting_code"]
        self.assertEqual(notes, [{"file": "ADNotes/Commands.swift", "line": 2,
                                  "what": "NSScriptCommand subclass OpenCommand"}])
        self.assertEqual(result["apps"]["browser"]["app_scripting_code"], [])

    def test_json_shape(self):
        code, out, _ = self.run_cli("--kitchen", str(self.kitchen), "--json")
        result = json.loads(out)
        self.assertEqual(code, 1)
        self.assertEqual(set(result), {"ok", "apps", "summary"})
        self.assertIsInstance(result["ok"], bool)
        for key, info in result["apps"].items():
            self.assertEqual(set(info), {"features", "missing", "app_scripting_code"})
            for entry in info["missing"]:
                self.assertEqual(set(entry), {"feature", "gaps"})
                self.assertTrue(set(entry["gaps"]) <= {"no_fragment", "no_registration"})
            self.assertEqual(result["summary"][key], {
                "features": len(info["features"]),
                "missing": len(info["missing"]),
                "app_scripting_code": len(info["app_scripting_code"]),
            })
        code, result = self.result("--app", "notes")
        self.assertEqual(code, 0)
        self.assertTrue(result["ok"])

    def test_unknown_app_refused(self):
        code, out, err = self.run_cli("--kitchen", str(self.kitchen), "--app", "nope")
        self.assertEqual(code, 2)
        self.assertEqual(out, "")
        self.assertIn("'nope'", err)
        for key in ("kitchen", "notes", "terminal", "git", "browser"):
            self.assertIn(key, err)

    def test_missing_never_grows(self):
        _, baseline = self.result()
        baseline_path = write(self.root / "baseline.json", json.dumps(baseline))
        code, same = self.result("--baseline", str(baseline_path))
        self.assertEqual(same["grew"], {})
        self.assertEqual(code, 1)  # still not ok, but nothing grew
        # Notes was clean; it now constructs a feature with no fragment.
        write(self.kitchen / "ADNotes/ADNotesFeatures.swift", "let a = FullFeature()\nlet b = NoFragmentFeature()\n")
        code, grown = self.result("--baseline", str(baseline_path), "--app", "notes")
        self.assertEqual(code, 1)
        self.assertEqual(grown["grew"], {"notes": ["NoFragmentFeature"]})
        # Back to the baseline's list: nothing grew and the app passes.
        write(self.kitchen / "ADNotes/ADNotesFeatures.swift", "let a = FullFeature()\n")
        code, shrunk = self.result("--baseline", str(baseline_path), "--app", "notes")
        self.assertEqual((code, shrunk["grew"]), (0, {}))


if __name__ == "__main__":
    unittest.main()
