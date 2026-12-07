#!/usr/bin/env python3
"""Tests for compose_sdef.py: composing an app's scripting dictionary from the
toolkit's fragments (cases 1.1.1-1.1.11).

Run: python3 -m unittest tools/apple/compose_sdef_test.py
"""
from __future__ import annotations

import ast
import os
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import compose_sdef as cs  # noqa: E402
import scripting_features as sf  # noqa: E402

COMPOSER = HERE / "compose_sdef.py"
SDP = Path("/usr/bin/sdp")
TITLE = "Test Scripting"

STANDARD = """<?xml version="1.0" encoding="UTF-8"?>
<fragment>
    <!-- Standard Suite -->
    <suite name="Standard Suite" code="????" description="Common classes and commands.">
        <command name="quit" code="aevtquit" description="Quit the application."/>
        <class name="application" code="capp" description="The application.">
            <cocoa class="NSApplication"/>
            <property name="name" code="pnam" type="text" access="r"/>
            <property name="version" code="vers" type="text" access="r"/>
        </class>
        <command name="count" code="corecnte">
            <cocoa class="NSCountCommand"/>
            <direct-parameter type="specifier"/>
            <parameter name="each" code="kocl" type="type" optional="yes">
                <cocoa key="ObjectClass"/>
            </parameter>
            <result type="integer"/>
        </command>
    </suite>
</fragment>
"""

NOTES = """<?xml version="1.0" encoding="UTF-8"?>
<fragment feature="NotesCoordinator">
    <suite name="Kitchen Suite" code="Whpt" description="Kitchen things.">
        <class-extension extends="application" description="Kitchen application properties.">
            <cocoa class="NSApplication"/>
            <element type="note" access="r">
                <cocoa key="scriptingNotes"/>
            </element>
            <property name="note count" code="WpNc" type="integer" access="r"/>
        </class-extension>
        <class name="note" code="WpNo" plural="notes" description="A note &amp; its text.">
            <cocoa class="ScriptableNote"/>
            <property name="id" code="ID  " type="text" access="r"/>
            <property name="name" code="pnam" type="text"/>
        </class>
        <command name="new note" code="WhptNwNt">
            <cocoa class="NewNoteCommand"/>
            <parameter name="text" code="Ntxt" type="text" optional="yes"/>
        </command>
    </suite>
</fragment>
"""

TERMINAL = """<?xml version="1.0" encoding="UTF-8"?>
<fragment feature="TerminalCoordinator">
    <suite name="Kitchen Suite" code="Whpt" description="Kitchen things.">
        <class-extension extends="application">
            <cocoa class="NSApplication"/>
            <element type="terminal session" access="r">
                <cocoa key="scriptingTerminalSessions"/>
            </element>
        </class-extension>
        <class name="terminal session" code="WpTS" plural="terminal sessions">
            <cocoa class="ScriptableTerminalSession"/>
            <property name="id" code="ID  " type="text" access="r"/>
        </class>
        <command name="activate pane" code="WhptAcPn"/>
    </suite>
</fragment>
"""


def suite(body: str, feature: str | None = None, name: str = "Kitchen Suite", code: str = "Whpt") -> str:
    attr = f' feature="{feature}"' if feature else ""
    return f'<fragment{attr}>\n<suite name="{name}" code="{code}">\n{body}\n</suite>\n</fragment>\n'


class ComposeFixture(unittest.TestCase):
    def setUp(self):
        self._temp = tempfile.TemporaryDirectory(prefix="compose_sdef_test_")
        self.root = Path(self._temp.name)

    def tearDown(self):
        self._temp.cleanup()

    def write(self, relative: str, text: str) -> Path:
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def run_cli(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run([sys.executable, str(COMPOSER), *args], capture_output=True, text=True)

    def assertClash(self, paths, *needles):
        with self.assertRaises(cs.CompositionError) as caught:
            cs.compose(paths, TITLE)
        message = str(caught.exception)
        self.assertEqual(caught.exception.exit_code, 1)
        self.assertIn("clash", message)
        for path in paths:
            self.assertIn(str(path), message)
        for needle in needles:
            self.assertIn(needle, message)
        return message

    def make_sdk(self) -> Path:
        """A toolkit with AppFeature, two features and three fragments."""
        sdk = self.root / "SDK"
        self.write("SDK/macOS/UI/AppShell/AppFeature.swift", "open class AppFeature {}\n")
        self.write("SDK/macOS/Features/Notes/NotesCoordinator.swift", "public final class NotesCoordinator: AppFeature {}\n")
        self.write("SDK/macOS/Features/Terminal/TerminalCoordinator.swift",
                   "public final class TerminalCoordinator: AppFeature {}\n")
        self.write("SDK/macOS/Features/Unscripted/QuietFeature.swift", "public final class QuietFeature: AppFeature {}\n")
        self.write("SDK/macOS/UI/AppShell/Scripting/StandardSuite.sdef-fragment", STANDARD)
        self.write("SDK/macOS/Features/Notes/Scripting/NotesCoordinator.sdef-fragment", NOTES)
        self.write("SDK/macOS/Features/Terminal/Scripting/TerminalCoordinator.sdef-fragment", TERMINAL)
        return sdk


class FragmentIndexTests(ComposeFixture):
    """1.1.1, 1.1.2: each fragment names one real feature; no feature has two."""

    def test_every_fragment_names_one_feature(self):
        sdk = self.make_sdk()
        index = sf.fragments(sdk)
        self.assertEqual(sorted(index["by_feature"]), ["NotesCoordinator", "TerminalCoordinator"])
        self.assertEqual(len(index["base"]), 1)
        ghost = self.write("SDK/macOS/Features/Ghost/Ghost.sdef-fragment", '<fragment feature="GhostFeature"/>\n')
        with self.assertRaises(sf.ScriptingFeaturesError) as caught:
            sf.fragments(sdk)
        self.assertIn(str(ghost), str(caught.exception))
        self.assertIn("GhostFeature", str(caught.exception))
        # The real toolkit: every fragment it holds names an AppFeature subclass.
        real = sf.default_sdk_dir()
        features = sf.toolkit_features(real)
        self.assertTrue(set(sf.fragments(real, features)["by_feature"]) <= set(features))

    def test_no_feature_has_two_fragments(self):
        sdk = self.make_sdk()
        first = sdk / "macOS/Features/Notes/Scripting/NotesCoordinator.sdef-fragment"
        second = self.write("SDK/macOS/Features/Notes/Other/NotesAgain.sdef-fragment", NOTES)
        with self.assertRaises(sf.ScriptingFeaturesError) as caught:
            sf.fragments(sdk)
        self.assertIn(str(first), str(caught.exception))
        self.assertIn(str(second), str(caught.exception))
        with self.assertRaises(cs.CompositionError):
            cs.compose_for_app(sdk, [self.write("App/F.swift", "_ = NotesCoordinator()\n").parent], TITLE)
        # The real toolkit indexes without a duplicate (fragments() raises on one).
        sf.fragments(sf.default_sdk_dir())


class ComposerTests(ComposeFixture):
    def test_composer_is_python_under_tools_apple(self):
        self.assertTrue(COMPOSER.is_file())
        self.assertEqual((COMPOSER.parent.parent.name, COMPOSER.parent.name), ("tools", "apple"))
        text = COMPOSER.read_text(encoding="utf-8")
        self.assertTrue(text.startswith("#!/usr/bin/env python3"))
        ast.parse(text)
        self.assertFalse(list(HERE.glob("compose_sdef*.sh")))

    def test_empty_list_refused(self):
        with self.assertRaises(cs.CompositionError) as caught:
            cs.compose([], TITLE)
        self.assertEqual(caught.exception.exit_code, 2)
        self.assertIn("no fragments", str(caught.exception))
        # The CLI, for an app whose toolkit has no fragments at all.
        self.write("SDK/macOS/AppFeature.swift", "open class AppFeature {}\n")
        app = self.write("App/F.swift", "let x = 1\n").parent
        output = self.root / "out/Scripting.sdef"
        result = self.run_cli("--toolkit", str(self.root / "SDK"), "--app-sources", str(app),
                              "--title", TITLE, "--output", str(output))
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("no fragments", result.stderr)
        self.assertFalse(output.exists())

    def test_one_fragment(self):
        path = self.write("Standard.sdef-fragment", STANDARD)
        data = cs.compose([path], TITLE)
        self.assertTrue(data.startswith(b'<?xml version="1.0" encoding="UTF-8"?>\n'
                                        b'<!DOCTYPE dictionary SYSTEM "file://localhost/System/Library/DTDs/sdef.dtd">\n'
                                        b'<dictionary title="Test Scripting" xmlns:xi="http://www.w3.org/2003/XInclude">\n'))
        root = ET.fromstring(data)
        self.assertEqual(root.tag, "dictionary")
        suites = root.findall("suite")
        self.assertEqual([s.get("code") for s in suites], ["????"])
        # Classes, then commands by name; each element's children as written.
        self.assertEqual([(c.tag, c.get("name")) for c in suites[0]],
                         [("class", "application"), ("command", "count"), ("command", "quit")])
        self.assertEqual([p.get("name") for p in suites[0].find("class").findall("property")], ["name", "version"])
        self.assertEqual([c.tag for c in suites[0].findall("command")[0]], ["cocoa", "direct-parameter", "parameter", "result"])
        self.assertNotIn(b"<!--", data)
        # The CLI writes it, making the parent folders.
        output = self.root / "deep/er/Scripting.sdef"
        result = self.run_cli("--fragment", str(path), "--title", TITLE, "--output", str(output))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.read_bytes(), data)
        self.assertEqual([p.name for p in output.parent.iterdir()], ["Scripting.sdef"])

    def test_several_fragments_merge(self):
        paths = [self.write("b/Terminal.sdef-fragment", TERMINAL), self.write("a/Notes.sdef-fragment", NOTES),
                 self.write("c/Standard.sdef-fragment", STANDARD)]
        root = ET.fromstring(cs.compose(paths, TITLE))
        suites = root.findall("suite")
        self.assertEqual([s.get("code") for s in suites], ["????", "Whpt"])
        kitchen = suites[1]
        self.assertEqual([(c.tag, c.get("name") or c.get("extends")) for c in kitchen],
                         [("class", "note"), ("class", "terminal session"), ("class-extension", "application"),
                          ("command", "activate pane"), ("command", "new note")])
        extensions = kitchen.findall("class-extension")
        self.assertEqual(len(extensions), 1)
        self.assertEqual([c.tag for c in extensions[0]], ["cocoa", "element", "property", "element"])
        self.assertEqual([e.get("type") for e in extensions[0].findall("element")], ["note", "terminal session"])
        self.assertEqual(extensions[0].get("description"), "Kitchen application properties.")
        self.assertEqual(kitchen.find("class[@name='note']").get("description"), "A note & its text.")

    def test_application_extensions_from_two_fragments_merge(self):
        a = self.write("a.sdef-fragment", suite(
            '<class-extension extends="application"><property name="alpha" code="WpAl" type="text"/></class-extension>'))
        b = self.write("b.sdef-fragment", suite(
            '<class-extension extends="application"><property name="beta" code="WpBe" type="text"/></class-extension>'))
        root = ET.fromstring(cs.compose([a, b], TITLE))
        extensions = root.findall("suite/class-extension")
        self.assertEqual(len(extensions), 1)
        self.assertEqual([p.get("name") for p in extensions[0]], ["alpha", "beta"])

    def test_class_and_property_may_share_name_and_code(self):
        # The Kitchen's dictionary: class project WpPj and property project WpPj;
        # name/pnam and id/"ID  " on many classes.
        a = self.write("projects.sdef-fragment", suite(
            '<class name="project" code="WpPj" plural="projects">'
            '<property name="id" code="ID  " type="text"/><property name="name" code="pnam" type="text"/></class>'))
        b = self.write("windows.sdef-fragment", suite(
            '<class name="project window" code="WpPW" plural="project windows">'
            '<property name="project" code="WpPj" type="project"/>'
            '<property name="id" code="ID  " type="text"/><property name="name" code="pnam" type="text"/></class>'))
        root = ET.fromstring(cs.compose([a, b], TITLE))
        self.assertEqual(sorted(c.get("name") for c in root.findall("suite/class")), ["project", "project window"])

    def test_missing_fragment_named(self):
        present = self.write("Standard.sdef-fragment", STANDARD)
        missing = self.root / "nowhere/Missing.sdef-fragment"
        output = self.root / "Scripting.sdef"
        result = self.run_cli("--fragment", str(present), str(missing), "--title", TITLE, "--output", str(output))
        self.assertEqual(result.returncode, 1)
        self.assertIn(str(missing), result.stderr)
        self.assertFalse(output.exists())

    def test_malformed_fragment_named(self):
        bad = self.write("Bad.sdef-fragment", '<fragment>\n<suite name="S" code="Whpt">\n<class name="x" code="WpXx">\n</suite>\n</fragment>\n')
        result = self.run_cli("--fragment", str(bad), "--title", TITLE, "--output", str(self.root / "o.sdef"))
        self.assertEqual(result.returncode, 1)
        self.assertIn(str(bad), result.stderr)
        self.assertIn("line 4", result.stderr)
        wrong_root = self.write("Root.sdef-fragment", '<dictionary title="x"/>\n')
        result = self.run_cli("--fragment", str(wrong_root), "--title", TITLE, "--output", str(self.root / "o.sdef"))
        self.assertEqual(result.returncode, 1)
        self.assertIn(str(wrong_root), result.stderr)
        self.assertIn("<fragment>", result.stderr)
        self.assertFalse((self.root / "o.sdef").exists())

    def test_duplicate_code_named(self):
        # One code, two class names.
        a = self.write("a.sdef-fragment", suite('<class name="alpha" code="WpXx"/>'))
        b = self.write("b.sdef-fragment", suite('<class name="beta" code="WpXx"/>'))
        self.assertClash([a, b], "WpXx")
        # One command code, two command names.
        c = self.write("c.sdef-fragment", suite('<command name="go" code="WhptGoGo"/>'))
        d = self.write("d.sdef-fragment", suite('<command name="run" code="WhptGoGo"/>'))
        self.assertClash([c, d], "WhptGoGo")
        # One suite code, two suite names.
        e = self.write("e.sdef-fragment", suite('<class name="e" code="WpEe"/>', name="One"))
        f = self.write("f.sdef-fragment", suite('<class name="f" code="WpFf"/>', name="Two"))
        self.assertClash([e, f], "Whpt")

    def test_duplicate_name_named(self):
        # One property name, two codes, on different classes.
        a = self.write("a.sdef-fragment", suite('<class name="alpha" code="WpAa"><property name="size" code="ptsz" type="integer"/></class>'))
        b = self.write("b.sdef-fragment", suite('<class name="beta" code="WpBb"><property name="size" code="pSiz" type="integer"/></class>'))
        self.assertClash([a, b], "size")
        # A class name and a property name disagreeing on the code.
        c = self.write("c.sdef-fragment", suite('<class name="project" code="WpPj"/>'))
        d = self.write("d.sdef-fragment", suite('<class name="window" code="WpWw"><property name="project" code="WpPX" type="text"/></class>'))
        self.assertClash([c, d], "project")
        # One command name, two codes.
        e = self.write("e.sdef-fragment", suite('<command name="go" code="WhptGoGo"/>', code="Aaaa", name="A"))
        f = self.write("f.sdef-fragment", suite('<command name="go" code="WhptGoGX"/>', code="Bbbb", name="B"))
        self.assertClash([e, f], "go")

    def test_duplicate_class_named(self):
        a = self.write("a.sdef-fragment", suite('<class name="note" code="WpNo"/>'))
        b = self.write("b.sdef-fragment", suite('<class name="note" code="WpNo"/>'))
        self.assertClash([a, b], "note")
        c = self.write("c.sdef-fragment", suite('<command name="go" code="WhptGoGo"/>'))
        d = self.write("d.sdef-fragment", suite('<command name="go" code="WhptGoGo"/>'))
        self.assertClash([c, d], "go")
        e = self.write("e.sdef-fragment", suite(
            '<class-extension extends="application"><property name="alpha" code="WpAl" type="text"/></class-extension>'))
        f = self.write("f.sdef-fragment", suite(
            '<class-extension extends="application"><property name="alpha" code="WpAl" type="text"/></class-extension>'))
        self.assertClash([e, f], "alpha")
        g = self.write("g.sdef-fragment", suite(
            '<class-extension extends="application"><element type="note"/></class-extension>'))
        h = self.write("h.sdef-fragment", suite(
            '<class-extension extends="application"><element type="note"/></class-extension>'))
        self.assertClash([g, h], "note")
        i = self.write("i.sdef-fragment", suite(
            '<class-extension extends="application"><cocoa class="NSApplication"/></class-extension>'))
        j = self.write("j.sdef-fragment", suite(
            '<class-extension extends="application"><cocoa class="OtherApplication"/></class-extension>'))
        self.assertClash([i, j], "application")

    def test_output_is_valid_sdef(self):
        paths = [self.write("Standard.sdef-fragment", STANDARD), self.write("Notes.sdef-fragment", NOTES),
                 self.write("Terminal.sdef-fragment", TERMINAL)]
        data = cs.compose(paths, TITLE)
        ET.fromstring(data)
        if not SDP.exists():
            self.skipTest("sdp is not installed; the XML parse above is the check")
        output = self.root / "Scripting.sdef"
        result = self.run_cli("--fragment", *map(str, paths), "--title", TITLE, "--output", str(output), "--sdp")
        self.assertEqual(result.returncode, 0, result.stderr)
        with tempfile.TemporaryDirectory() as header_dir:
            sdp = subprocess.run([str(SDP), "-fh", "--basename", "Check", "-o", header_dir, str(output)],
                                 capture_output=True, text=True)
            self.assertEqual(sdp.returncode, 0, sdp.stderr)
            self.assertTrue((Path(header_dir) / "Check.h").is_file())

    def test_deterministic(self):
        paths = [self.write("Standard.sdef-fragment", STANDARD), self.write("Notes.sdef-fragment", NOTES),
                 self.write("Terminal.sdef-fragment", TERMINAL)]
        first = cs.compose(paths, TITLE)
        self.assertEqual(cs.compose(paths, TITLE), first)
        self.assertEqual(cs.compose(list(reversed(paths)), TITLE), first)
        outputs = []
        for name in ("one.sdef", "two.sdef"):
            result = self.run_cli("--fragment", *map(str, paths), "--title", TITLE, "--output", str(self.root / name))
            self.assertEqual(result.returncode, 0, result.stderr)
            outputs.append((self.root / name).read_bytes())
        self.assertEqual(outputs[0], outputs[1])
        self.assertEqual(outputs[0], first)


class AppCompositionTests(ComposeFixture):
    def test_app_gets_base_plus_its_features(self):
        sdk = self.make_sdk()
        app = self.write("App/Features.swift", "let notes = NotesCoordinator()\nlet quiet = QuietFeature()\n").parent
        root = ET.fromstring(cs.compose_for_app(sdk, [app], TITLE))
        self.assertEqual([s.get("code") for s in root.findall("suite")], ["????", "Whpt"])
        names = {c.get("name") for c in root.iter("class")}
        self.assertIn("note", names)
        self.assertNotIn("terminal session", names)
        result = self.run_cli("--toolkit", str(sdk), "--app-sources", str(app), "--title", TITLE,
                              "--output", str(self.root / "out/Scripting.sdef"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "out/Scripting.sdef").read_bytes(), cs.compose_for_app(sdk, [app], TITLE))

    def test_sdp_flag_without_sdp_is_an_error(self):
        if SDP.exists():
            self.skipTest("sdp is installed")
        path = self.write("Standard.sdef-fragment", STANDARD)
        result = self.run_cli("--fragment", str(path), "--title", TITLE, "--output", str(self.root / "o.sdef"), "--sdp")
        self.assertEqual(result.returncode, 1)


if __name__ == "__main__":
    unittest.main()
