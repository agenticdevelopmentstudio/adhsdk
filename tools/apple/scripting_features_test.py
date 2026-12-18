#!/usr/bin/env python3
"""Tests for scripting_features.py: feature discovery, an app's features, the
fragment index and the suite's apps.

Run: python3 -m unittest tools/apple/scripting_features_test.py
"""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import scripting_features as sf  # noqa: E402

REAL_SDK = sf.default_sdk_dir()


def write(path: Path, text: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


class Fixture(unittest.TestCase):
    def setUp(self):
        self._temp = tempfile.TemporaryDirectory(prefix="scripting_features_test_")
        self.root = Path(self._temp.name)
        self.sdk = self.root / "SDK"
        write(self.sdk / "macOS/UI/AppShell/AppFeature.swift", "@MainActor\nopen class AppFeature {\n}\n")

    def tearDown(self):
        self._temp.cleanup()


class ToolkitFeaturesTests(Fixture):
    def test_direct_and_transitive_subclasses(self):
        write(self.sdk / "macOS/Features/Notes/NotesCoordinator.swift",
              "@MainActor\npublic final class NotesCoordinator: AppFeature {\n}\n")
        write(self.sdk / "macOS/Settings/Settings.swift",
              "public enum ComposableSettings {\n    open class AppCoordinator: AppFeature, Sendable {\n    }\n}\n")
        write(self.sdk / "macOS/Settings/Sub.swift", "final class SubCoordinator: ComposableSettings.AppCoordinator {}\n")
        features = sf.toolkit_features(self.sdk)
        self.assertEqual(sorted(features), ["AppCoordinator", "NotesCoordinator", "SubCoordinator"])
        self.assertTrue(features["NotesCoordinator"].endswith("NotesCoordinator.swift"))

    def test_generics_attributes_and_line_breaks(self):
        write(self.sdk / "macOS/A.swift",
              "@MainActor @objc(Foo)\npublic final class GenericFeature<Model: Codable>\n    : AppFeature,\n"
              "      SomeProtocol where Model: Sendable\n{\n}\n")
        write(self.sdk / "macOS/B.swift", "open class Base<T>: AppFeature {}\nclass Derived: Base<Int>, P {}\n")
        self.assertEqual(sorted(sf.toolkit_features(self.sdk)), ["Base", "Derived", "GenericFeature"])

    def test_comments_strings_tests_and_non_features_ignored(self):
        write(self.sdk / "macOS/C.swift",
              "// class Commented: AppFeature {}\n/* class Blocked: AppFeature { } */\n"
              "let s = \"class Quoted: AppFeature {\"\nclass Plain: NSObject {}\n"
              "class Owner { class func make() -> Int { 1 } }\n")
        write(self.sdk / "macOS/Tests/Fake.swift", "class FakeFeature: AppFeature {}\n")
        write(self.sdk / "Core/Outside.swift", "class OutsideFeature: AppFeature {}\n")
        self.assertEqual(sf.toolkit_features(self.sdk), {})

    def test_missing_macos_folder_is_an_error(self):
        with self.assertRaises(sf.ScriptingFeaturesError):
            sf.toolkit_features(self.root / "nowhere")

    def test_real_toolkit_features(self):
        features = sf.toolkit_features(REAL_SDK)
        for name in ("NotesCoordinator", "AppCoordinator", "TerminalCoordinator", "ProjectsCoordinator",
                     "FileBrowserWindowsFeature", "DocumentWindowsFeature", "NotationsFeature", "AIChatCoordinator"):
            self.assertIn(name, features)
        self.assertNotIn("AppFeature", features)
        self.assertGreaterEqual(len(features), 24)


class AppFeaturesTests(Fixture):
    def test_constructor_calls_only(self):
        app = self.root / "App"
        write(app / "Features.swift",
              "let notes = NotesCoordinator(store: s)\n"
              "let settings = ComposableSettings.AppCoordinator(panels: [])\n"
              "let t = TerminalCoordinator.init(x: 1)\n"
              "let x: ProjectsCoordinator? = nil\n"
              "let y = MyFileBrowserWindowsFeature()\n"
              "// DocumentWindowsFeature()\n"
              "let z = \"AIChatCoordinator()\"\n")
        features = ["NotesCoordinator", "AppCoordinator", "TerminalCoordinator", "ProjectsCoordinator",
                    "FileBrowserWindowsFeature", "DocumentWindowsFeature", "AIChatCoordinator"]
        self.assertEqual(sf.app_features([app], features), ["AppCoordinator", "NotesCoordinator", "TerminalCoordinator"])

    def test_app_subclass_of_a_feature_composes_it(self):
        app = self.root / "App"
        write(app / "Settings.swift",
              "final class MySettings: ComposableSettings.AppCoordinator {}\n"
              "class BaseTerminal: TerminalCoordinator, Sendable {}\n"
              "final class MyTerminal: BaseTerminal {}\n"
              "final class Unused: NotesCoordinator {}\n")
        write(app / "Features.swift", "let s = MySettings(panels: [])\nlet t = MyTerminal.init()\n")
        features = ["AppCoordinator", "TerminalCoordinator", "NotesCoordinator"]
        self.assertEqual(sf.app_features([app], features), ["AppCoordinator", "TerminalCoordinator"])

    def test_several_folders(self):
        write(self.root / "A/a.swift", "_ = NotesCoordinator()\n")
        write(self.root / "B/sub/b.swift", "_ = TerminalCoordinator ()\n")
        self.assertEqual(sf.app_features([self.root / "A", self.root / "B"], ["NotesCoordinator", "TerminalCoordinator"]),
                         ["NotesCoordinator", "TerminalCoordinator"])

    def test_missing_folder_is_an_error(self):
        with self.assertRaises(sf.ScriptingFeaturesError):
            sf.app_features([self.root / "nowhere"], ["NotesCoordinator"])

    def test_11_1_a_toolkit_factory_call_composes_its_feature(self):
        # Application suite phase 5 moved the settings coordinator's
        # construction into `ApplicationSuiteMembership.settingsCoordinator`,
        # and every app's dictionary lost `settings visible` and the
        # settings window's commands with it.
        write(self.sdk / "macOS/Settings/Settings.swift",
              "public enum ComposableSettings {\n    open class AppCoordinator: AppFeature {\n    }\n}\n")
        write(self.sdk / "macOS/Features/Suite/Membership.swift",
              "public final class Membership {\n"
              "    public func settingsCoordinator(\n"
              "        panels: [Panel] = [],\n"
              "        arrangement: @escaping ([Panel]) -> [Panel]\n"
              "    ) -> ComposableSettings.AppCoordinator {\n"
              "        ComposableSettings.AppCoordinator()\n    }\n"
              "    public func coordinator(for id: String) -> ComposableSettings.AppCoordinator? { nil }\n"
              "    public func arrange(_ p: [Panel], by: (Panel) -> AppCoordinator) -> [Panel] { p }\n"
              "}\n")
        features = sf.toolkit_features(self.sdk)
        factories = sf.toolkit_factories(self.sdk, features)
        self.assertEqual(factories, {"settingsCoordinator": {"AppCoordinator"}})
        app = self.root / "App"
        write(app / "Features.swift", "self.settingsCoordinator = suite.settingsCoordinator(\n    panels: [])\n")
        self.assertEqual(sf.app_features([app], features, factories), ["AppCoordinator"])
        self.assertEqual(sf.app_features([app], features), [])

    def test_11_1_a_factory_name_declared_elsewhere_for_something_else_composes_nothing(self):
        write(self.sdk / "macOS/Settings/Settings.swift", "open class AppCoordinator: AppFeature {\n}\n")
        write(self.sdk / "macOS/A.swift", "func make() -> AppCoordinator { AppCoordinator() }\n")
        write(self.sdk / "macOS/B.swift", "func make() -> Int { 1 }\n")
        self.assertEqual(sf.toolkit_factories(self.sdk, sf.toolkit_features(self.sdk)), {})

    def test_11_r2_b_k_a_factory_name_returning_two_features_composes_neither(self):
        # Review round 2 finding B: one call composes one feature, so a name
        # the toolkit declares returning two different features is ambiguous.
        write(self.sdk / "macOS/Settings/Settings.swift",
              "open class AppCoordinator: AppFeature {\n}\nopen class OtherFeature: AppFeature {\n}\n")
        write(self.sdk / "macOS/A.swift", "func make() -> AppCoordinator { AppCoordinator() }\n")
        write(self.sdk / "macOS/B.swift", "func make() -> OtherFeature { OtherFeature() }\n")
        self.assertEqual(sf.toolkit_factories(self.sdk, sf.toolkit_features(self.sdk)), {})

    def test_11_1_every_suite_app_composes_the_settings_coordinator(self):
        kitchen = sf.default_kitchen_root()
        if kitchen is None:
            self.skipTest("this toolkit is not inside a Kitchen checkout")
        features = sf.toolkit_features(REAL_SDK)
        factories = sf.toolkit_factories(REAL_SDK, features)
        for key, dirs in sf.suite_apps(kitchen).items():
            with self.subTest(app=key):
                self.assertIn("AppCoordinator", sf.app_features(dirs, features, factories))

    def test_11_r1_6_k_app_function_of_a_factory_name_returning_something_else_composes_nothing(self):
        # Review finding 6: the app declares its own `settingsCoordinator`
        # returning something else, so `.settingsCoordinator(` may be its
        # own call and must not compose AppCoordinator.
        factories = {"settingsCoordinator": {"AppCoordinator"}}
        features = ["AppCoordinator"]
        app = self.root / "App"
        write(app / "Own.swift",
              "final class Router {\n"
              "    func settingsCoordinator(for id: String) -> RouterSettings { RouterSettings() }\n"
              "}\n")
        write(app / "Features.swift", "let s = router.settingsCoordinator(for: \"x\")\n")
        self.assertEqual(sf.app_features([app], features, factories), [])
        # An app function of the name that returns the same feature leaves
        # the factory counted, and an unrelated app function changes nothing.
        write(app / "Own.swift",
              "func settingsCoordinator() -> ComposableSettings.AppCoordinator { suite.settingsCoordinator() }\n"
              "func other() -> Int { 1 }\n")
        self.assertEqual(sf.app_features([app], features, factories), ["AppCoordinator"])


class FragmentsTests(Fixture):
    def setUp(self):
        super().setUp()
        write(self.sdk / "macOS/Features/Notes/NotesCoordinator.swift", "final class NotesCoordinator: AppFeature {}\n")

    def test_base_and_feature_fragments(self):
        base = write(self.sdk / "macOS/UI/AppShell/Scripting/StandardSuite.sdef-fragment", "<fragment/>\n")
        notes = write(self.sdk / "macOS/Features/Notes/Scripting/NotesCoordinator.sdef-fragment",
                      '<fragment feature="NotesCoordinator"/>\n')
        result = sf.fragments(self.sdk)
        self.assertEqual(result, {"base": [str(base)], "by_feature": {"NotesCoordinator": str(notes)}})

    def test_unknown_feature_names_the_file(self):
        ghost = write(self.sdk / "macOS/X/Ghost.sdef-fragment", '<fragment feature="Ghost"/>\n')
        with self.assertRaises(sf.ScriptingFeaturesError) as caught:
            sf.fragments(self.sdk)
        self.assertIn(str(ghost), str(caught.exception))
        self.assertIn("Ghost", str(caught.exception))

    def test_two_fragments_for_one_feature_name_both(self):
        a = write(self.sdk / "macOS/A/NotesCoordinator.sdef-fragment", '<fragment feature="NotesCoordinator"/>\n')
        b = write(self.sdk / "macOS/B/NotesCoordinator.sdef-fragment", '<fragment feature="NotesCoordinator"/>\n')
        with self.assertRaises(sf.ScriptingFeaturesError) as caught:
            sf.fragments(self.sdk)
        self.assertIn(str(a), str(caught.exception))
        self.assertIn(str(b), str(caught.exception))

    def test_malformed_fragment_names_the_file(self):
        bad = write(self.sdk / "macOS/A/Bad.sdef-fragment", "<fragment>\n<suite>\n</fragment>\n")
        with self.assertRaises(sf.ScriptingFeaturesError) as caught:
            sf.fragments(self.sdk)
        self.assertIn(str(bad), str(caught.exception))

    def test_real_toolkit_fragments_index(self):
        features = sf.toolkit_features(REAL_SDK)
        result = sf.fragments(REAL_SDK, features)
        self.assertTrue(set(result["by_feature"]) <= set(features))

    def test_real_quit_command_is_script_quit_command(self):
        """`quit` names the toolkit's ScriptQuitCommand and the `application`
        class has no `responds-to quit`. NSQuitCommand has no implementation
        of its own, so once a script command had loaded the dictionary a quit
        event fell to NSScriptCommand's do-nothing default and the app kept
        running; a responds-to would send the command to NSApplication rather
        than run ScriptQuitCommand, which also ends a modal session first."""
        import xml.etree.ElementTree as ET
        result = sf.fragments(REAL_SDK, sf.toolkit_features(REAL_SDK))
        paths = list(result["base"]) + list(result["by_feature"].values())
        quits = []
        for path in paths:
            for command in ET.parse(path).getroot().iter("command"):
                if command.get("code") == "aevtquit":
                    cocoa = command.find("cocoa")
                    quits.append((path, None if cocoa is None else cocoa.get("class")))
        self.assertTrue(quits, "no fragment declares quit")
        for path, cls in quits:
            self.assertEqual(cls, "ScriptQuitCommand", path)
        handlers = []
        for path in paths:
            for cls in ET.parse(path).getroot().iter("class"):
                if cls.get("name") == "application":
                    for responds in cls.iter("responds-to"):
                        if responds.get("command") == "quit":
                            cocoa = responds.find("cocoa")
                            handlers.append(None if cocoa is None else cocoa.get("method"))
        self.assertEqual(handlers, [])


class SuiteAppsTests(unittest.TestCase):
    PINNED = {
        "code": ["App/Sources/App"],
        "notes": ["ADNotes"],
        "terminal": ["ADTerminal"],
        "git": ["AD" "Git"],
        "browser": ["ADWeb"],
    }

    def test_mapping_pinned(self):
        with tempfile.TemporaryDirectory() as temp:
            apps = sf.suite_apps(Path(temp))
            self.assertEqual({k: [str(p.relative_to(temp)) for p in v] for k, v in apps.items()}, self.PINNED)
            self.assertEqual(list(apps), list(self.PINNED))

    def test_keys_follow_the_kitchen_table(self):
        with tempfile.TemporaryDirectory() as temp:
            write(Path(temp) / "Scripts/suite_apps.py",
                  "APPS = (\n" + "".join(f'    SuiteApp("{k}", "S", "P", "id", "cli"),\n'
                                        for k in ("notes", "code", "terminal", "git", "browser")) + ")\n")
            self.assertEqual(list(sf.suite_apps(Path(temp))), ["notes", "code", "terminal", "git", "browser"])
            write(Path(temp) / "Scripts/suite_apps.py",
                  "APPS = (\n" + "".join(f'    SuiteApp("{k}", "S", "P", "id", "cli"),\n'
                                        for k in ("code", "notes", "terminal", "git", "browser"))
                  + '    SuiteApp("email", "S", "P", "id", "cli",\n             composes_scripting=False),\n)\n')
            self.assertEqual(list(sf.suite_apps(Path(temp))), ["code", "notes", "terminal", "git", "browser"])
            write(Path(temp) / "Scripts/suite_apps.py", 'APPS = (SuiteApp("code", "S", "P", "id", "cli"),\n'
                                                       '        SuiteApp("mail", "S", "P", "id", "cli"))\n')
            with self.assertRaises(sf.ScriptingFeaturesError):
                sf.suite_apps(Path(temp))

    def test_real_kitchen_table_matches(self):
        kitchen = sf.default_kitchen_root()
        if kitchen is None:
            self.skipTest("this toolkit is not inside a Kitchen checkout")
        self.assertEqual(set(sf.suite_apps(kitchen)), set(self.PINNED))
        for dirs in sf.suite_apps(kitchen).values():
            for d in dirs:
                self.assertTrue(d.is_dir(), d)

    def test_unknown_key_is_an_error(self):
        with tempfile.TemporaryDirectory() as temp:
            with self.assertRaises(sf.ScriptingFeaturesError) as caught:
                sf.app_source_dirs(Path(temp), "mail")
            self.assertIn("code", str(caught.exception))


class CLITests(Fixture):
    def test_json(self):
        write(self.sdk / "macOS/N.swift", "final class NotesCoordinator: AppFeature {}\n")
        kitchen = self.root / "Kitchen"
        write(kitchen / "ADNotes/F.swift", "_ = NotesCoordinator()\n")
        result = subprocess.run([sys.executable, str(HERE / "scripting_features.py"), "--toolkit", str(self.sdk),
                                 "--kitchen", str(kitchen), "--app", "notes", "--json"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(result.stdout)
        self.assertEqual(list(data["features"]), ["NotesCoordinator"])
        self.assertEqual(data["apps"]["notes"]["features"], ["NotesCoordinator"])
        self.assertEqual(data["apps"]["notes"]["features_without_fragment"], ["NotesCoordinator"])

    def test_unknown_app_exits_1(self):
        result = subprocess.run([sys.executable, str(HERE / "scripting_features.py"), "--toolkit", str(self.sdk),
                                 "--kitchen", str(self.root), "--app", "mail", "--json"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("mail", result.stderr)


if __name__ == "__main__":
    unittest.main()
