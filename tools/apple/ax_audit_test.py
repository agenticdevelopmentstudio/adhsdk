#!/usr/bin/env python3
"""Tests for ax_audit.py: the accessibility audit, over an in-memory tree.

Run: python3 -m pytest tools/apple/ax_audit_test.py -q
 or: python3 tools/apple/ax_audit_test.py

No PyObjC and no running app: `FakeBackend` answers the `AXBackend` protocol
from `FakeElement`s, and `pid_running` is patched to say the pid is alive.
"""
from __future__ import annotations

import contextlib
import io
import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import ax_audit  # noqa: E402

SCRIPT = Path(__file__).resolve().parent / "ax_audit.py"
PID = 4242
NO_VALUE = object()


class FakeElement:
    def __init__(self, role=None, *, subrole=None, title=None, identifier=None,
                 description=None, value=NO_VALUE, actions=(), children=(), frame=None):
        self.attrs = {}
        for name, attr in (("AXRole", role), ("AXSubrole", subrole), ("AXTitle", title),
                           ("AXIdentifier", identifier), ("AXDescription", description)):
            if attr is not None:
                self.attrs[name] = attr
        if value is not NO_VALUE:
            self.attrs["AXValue"] = value
        self.actions = list(actions)
        self.kids = list(children)
        self.frame = frame
        self.reads: list[str] = []


def button(identifier="b", title="OK", **kw):
    kw.setdefault("actions", ["AXPress"])
    return FakeElement("AXButton", identifier=identifier, title=title, **kw)


def window(title, *children, subrole="AXStandardWindow", frame=None):
    return FakeElement("AXWindow", subrole=subrole, title=title, children=children,
                       frame=frame or [0, 0, 400, 300])


class FakeApp:
    def __init__(self, windows=(), extra_children=(), menu_bar=None, extras=None,
                 server=(), trusted=True, windows_error=0, locked=False):
        self.element = FakeElement("AXApplication")
        self.windows = list(windows)
        self.extra_children = list(extra_children)
        self.menu_bar = menu_bar
        self.extras = extras
        self.server = list(server)
        self.trusted = trusted
        self.locked = locked
        self.windows_error = windows_error


class FakeBackend:
    def __init__(self, app: FakeApp):
        self.app = app

    def is_trusted(self):
        return self.app.trusted

    def screen_locked(self):
        return self.app.locked

    def application(self, pid):
        return self.app.element

    def copy_attribute(self, element, name):
        element.reads.append(name)
        if element is self.app.element:
            if name == "AXWindows":
                if self.app.windows_error:
                    return self.app.windows_error, None
                return 0, list(self.app.windows)
            if name == "AXMenuBar" and self.app.menu_bar is not None:
                return 0, self.app.menu_bar
            if name == "AXExtrasMenuBar" and self.app.extras is not None:
                return 0, self.app.extras
        if name in element.attrs:
            return 0, element.attrs[name]
        return ax_audit.AX_ERROR_NO_VALUE, None

    def attribute(self, element, name):
        err, value = self.copy_attribute(element, name)
        return value if err == 0 else None

    def attribute_names(self, element):
        return list(element.attrs)

    def action_names(self, element):
        return list(element.actions)

    def children(self, element):
        if element is self.app.element:
            return list(self.app.windows) + list(self.app.extra_children)
        return list(element.kids)

    def same(self, a, b):
        return a is b

    def frame(self, element):
        return element.frame

    def window_server_windows(self, pid):
        return list(self.app.server)


def run_audit(app: FakeApp, include_menus=True) -> dict:
    with mock.patch.object(ax_audit, "pid_running", return_value=True):
        return ax_audit.audit(FakeBackend(app), PID, include_menus=include_menus)


def problems(report) -> list[tuple[str, list[str]]]:
    return [(f["path"], f["problems"]) for f in report["findings"]]


class ScriptTests(unittest.TestCase):
    def test_script_is_python_and_takes_pid(self):
        self.assertEqual(SCRIPT.suffix, ".py")
        self.assertTrue(SCRIPT.read_text().startswith("#!/usr/bin/env python3"))
        self.assertEqual(SCRIPT.parent.name, "apple")
        self.assertEqual(SCRIPT.parent.parent.name, "tools")
        parser = ax_audit.build_parser()
        options = {o for action in parser._actions for o in action.option_strings}
        self.assertIn("--pid", options)
        for by_name in ("--app", "--name", "--bundle", "--bundle-id"):
            self.assertNotIn(by_name, options)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as refused:
            parser.parse_args([])
        self.assertEqual(refused.exception.code, 2)
        self.assertEqual(parser.parse_args(["--pid", "7"]).pid, 7)

    def test_dead_pid_errors(self):
        child = subprocess.Popen([sys.executable, "-c", "pass"])
        child.wait()
        out = io.StringIO()

        def no_backend():
            raise AssertionError("a dead pid must be refused before the backend loads")

        with contextlib.redirect_stdout(out):
            code = ax_audit.main(["--pid", str(child.pid), "--json"], backend_factory=no_backend)
        self.assertEqual(code, 2)
        report = json.loads(out.getvalue())
        self.assertFalse(report["ok"])
        self.assertIn(str(child.pid), report["error"])
        self.assertIn("not running", report["error"])

    def test_untrusted_process_errors(self):
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                self.assertRaises(ax_audit.AuditError) as refused:
            ax_audit.audit(FakeBackend(FakeApp(trusted=False)), PID)
        self.assertIn("AXIsProcessTrusted", str(refused.exception))

    def test_locked_screen_errors(self):
        app = FakeApp(windows=[window("Main", button())], locked=True)
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                self.assertRaises(ax_audit.AuditError) as refused:
            ax_audit.audit(FakeBackend(app), PID)
        self.assertIn("screen is locked", str(refused.exception))
        self.assertEqual(app.windows[0].reads, [], "nothing is walked while locked")

    def test_report_is_json(self):
        app = FakeApp(windows=[window("Main", button(identifier=None))],
                      menu_bar=FakeElement("AXMenuBar"))
        out = io.StringIO()
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                contextlib.redirect_stdout(out):
            code = ax_audit.main(["--pid", str(PID), "--json"],
                                 backend_factory=lambda: FakeBackend(app))
        self.assertEqual(code, 0)
        report = json.loads(out.getvalue())
        self.assertTrue(report["ok"])
        self.assertEqual(report["pid"], PID)
        for key in ("windows", "findings", "summary", "unreached_windows"):
            self.assertIn(key, report)
        self.assertEqual(report["summary"]["findings"], 1)
        self.assertEqual(report["summary"]["by_problem"], {"no_identifier": 1})

    def test_fail_on_findings_exits_one(self):
        app = FakeApp(windows=[window("Main", button(identifier=None))])
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                contextlib.redirect_stdout(io.StringIO()):
            code = ax_audit.main(["--pid", str(PID), "--fail-on-findings"],
                                 backend_factory=lambda: FakeBackend(app))
        self.assertEqual(code, 1)


class WindowTests(unittest.TestCase):
    def test_no_windows_empty_report(self):
        report = run_audit(FakeApp(), include_menus=False)
        self.assertTrue(report["ok"])
        self.assertEqual(report["windows"], [])
        self.assertEqual(report["findings"], [])
        self.assertEqual(report["summary"]["elements"], 0)

    def test_one_window(self):
        report = run_audit(FakeApp(windows=[window("Main", button())]), include_menus=False)
        self.assertEqual([(w["title"], w["kind"], w["elements"]) for w in report["windows"]],
                         [("Main", "window", 2)])
        self.assertEqual(report["summary"]["interactive"], 1)

    def test_every_window_walked(self):
        app = FakeApp(windows=[window("One", button(identifier=None)),
                               window("Two", button(identifier=None)),
                               window("Three", button())])
        report = run_audit(app, include_menus=False)
        self.assertEqual([w["title"] for w in report["windows"]], ["One", "Two", "Three"])
        self.assertEqual(sorted(f["window"] for f in report["findings"]), ["One", "Two"])

    def test_menus_included(self):
        item = FakeElement("AXMenuItem", title="Open", identifier="menu.file.open",
                           actions=["AXPress"])
        untagged = FakeElement("AXMenuItem", title="Close", actions=["AXPress"])
        separator = FakeElement("AXMenuItem", title="")
        menu = FakeElement("AXMenu", children=[item, separator, untagged])
        apple = FakeElement("AXMenuBarItem", title="Apple", actions=["AXPress"],
                            children=[FakeElement("AXMenu", children=[
                                FakeElement("AXMenuItem", title="About This Mac",
                                            actions=["AXPress"])])])
        file_item = FakeElement("AXMenuBarItem", title="File", identifier="menu.file",
                                actions=["AXPress"], children=[menu])
        status = FakeElement("AXMenuBarItem", description="Kitchen", identifier="status",
                             actions=["AXPress"], children=[FakeElement("AXMenu", children=[
                                 FakeElement("AXMenuItem", title="Quick Note",
                                             actions=["AXPress"])])])
        app = FakeApp(menu_bar=FakeElement("AXMenuBar", children=[apple, file_item]),
                      extras=FakeElement("AXExtrasMenuBar", children=[status]))
        report = run_audit(app)
        self.assertEqual([(w["title"], w["kind"]) for w in report["windows"]],
                         [("menu bar", "menu bar"), ("status menu", "status menu")])
        self.assertEqual(problems(report), [
            ("AXMenuBar/AXMenuBarItem[File]/AXMenu/AXMenuItem[Close]", ["no_identifier"]),
            ("AXExtrasMenuBar/AXMenuBarItem[Kitchen]/AXMenu/AXMenuItem[Quick Note]",
             ["no_identifier"]),
        ])
        self.assertTrue(all(f["window"] in ("menu bar", "status menu")
                            for f in report["findings"]))
        self.assertFalse(any("Apple" in f["path"] for f in report["findings"]))
        self.assertEqual(run_audit(app, include_menus=False)["windows"], [])

    def test_non_activating_panel_included(self):
        panel = window("Quick Note", button(identifier=None), subrole="AXSystemDialog",
                       frame=[50, 50, 200, 100])
        main = window("Main", button())
        app = FakeApp(windows=[main], extra_children=[panel, main],
                      server=[{"number": 7, "title": None, "layer": 3, "onscreen": True,
                               "bounds": [50, 50, 200, 100]}])
        app.windows = [main]
        report = run_audit(app, include_menus=False)
        self.assertEqual([(w["title"], w["kind"]) for w in report["windows"]],
                         [("Main", "window"), ("Quick Note", "panel")])
        self.assertEqual([f["window"] for f in report["findings"]], ["Quick Note"])
        self.assertEqual(report["unreached_windows"], [])

    def test_sunk_window_included(self):
        sunk = window("Sunk", button(identifier=None), frame=[10, 10, 300, 200])
        unreachable = {"number": 9, "title": "Ghost", "layer": 0, "onscreen": False,
                       "bounds": [900, 900, 120, 80]}
        app = FakeApp(windows=[sunk],
                      server=[{"number": 8, "title": "Sunk", "layer": 0, "onscreen": False,
                               "bounds": [10, 10, 300, 200]},
                              unreachable,
                              {"number": 10, "title": None, "layer": 25, "onscreen": True,
                               "bounds": [0, 0, 30, 24]}])
        report = run_audit(app, include_menus=False)
        [entry] = report["windows"]
        self.assertEqual(entry["title"], "Sunk")
        self.assertIs(entry["onscreen"], False)
        self.assertEqual([f["window"] for f in report["findings"]], ["Sunk"])
        self.assertEqual(report["unreached_windows"], [unreachable])


class FindingTests(unittest.TestCase):
    def audit_one(self, element) -> dict:
        return run_audit(FakeApp(windows=[window("W", FakeElement("AXGroup", children=[element]))]),
                         include_menus=False)

    def test_flags_no_role(self):
        report = self.audit_one(FakeElement(None, title="Go", identifier="go",
                                            actions=["AXPress"]))
        self.assertEqual(problems(report), [("AXWindow[W]/AXGroup/?[Go]", ["no_role"])])

    def test_flags_no_label(self):
        report = self.audit_one(button(identifier="x", title=None))
        self.assertEqual(problems(report), [("AXWindow[W]/AXGroup/AXButton[x]", ["no_label"])])

    def test_flags_no_identifier(self):
        report = self.audit_one(button(identifier=None, title="Save"))
        self.assertEqual(problems(report),
                         [("AXWindow[W]/AXGroup/AXButton[Save]", ["no_identifier"])])
        [finding] = report["findings"]
        self.assertEqual(finding["window"], "W")
        self.assertEqual(finding["role"], "AXButton")
        self.assertEqual(finding["label"], "Save")
        self.assertIsNone(finding["identifier"])

    def test_flags_no_value(self):
        report = self.audit_one(FakeElement("AXCheckBox", title="Wrap", identifier="wrap",
                                            actions=["AXPress"]))
        self.assertEqual(problems(report),
                         [("AXWindow[W]/AXGroup/AXCheckBox[Wrap]", ["no_value"])])
        clean = self.audit_one(FakeElement("AXCheckBox", title="Wrap", identifier="wrap",
                                           value=0, actions=["AXPress"]))
        self.assertEqual(clean["findings"], [])
        empty_field = self.audit_one(FakeElement("AXTextField", description="Name",
                                                 identifier="name", value="",
                                                 actions=["AXConfirm"]))
        self.assertEqual(empty_field["findings"], [])

    def test_flags_no_action(self):
        report = self.audit_one(button(actions=[]))
        self.assertEqual(problems(report), [("AXWindow[W]/AXGroup/AXButton[OK]", ["no_action"])])

    def test_duplicate_identifier_in_window(self):
        report = run_audit(FakeApp(windows=[window(
            "W", button(identifier="pane.close", title="Close"),
            FakeElement("AXGroup", children=[button(identifier="pane.close", title="Close")]),
            button(identifier="unique", title="Other"))]), include_menus=False)
        [finding] = report["findings"]
        self.assertEqual(finding["problems"], ["duplicate_identifier"])
        self.assertEqual(finding["identifier"], "pane.close")
        self.assertEqual(finding["count"], 2)
        self.assertEqual(finding["window"], "W")
        self.assertEqual(report["summary"]["by_problem"], {"duplicate_identifier": 1})

    def test_same_identifier_two_windows_ok(self):
        report = run_audit(FakeApp(windows=[window("A", button(identifier="pane.close")),
                                            window("B", button(identifier="pane.close"))]),
                           include_menus=False)
        self.assertEqual(report["findings"], [])

    def test_described_element_clean(self):
        for element in (
                button(),
                FakeElement("AXSlider", description="Volume", identifier="vol", value=0.5,
                            actions=["AXIncrement", "AXDecrement"]),
                FakeElement("AXPopUpButton", title="Theme", identifier="theme",
                            actions=["AXPress", "AXShowMenu"]),
                FakeElement("AXTextField", subrole="AXSearchField", identifier="search",
                            value="", description="Search", actions=["AXConfirm"])):
            with self.subTest(role=element.attrs["AXRole"]):
                self.assertEqual(self.audit_one(element)["findings"], [])

    def test_numeric_label_value_is_no_label(self):
        # AppKit gives every menu item AXLabelValue 0.0; a separator read that as
        # its label and was flagged as a menu item "0.0" with no identifier.
        separator = FakeElement("AXMenuItem", title="", actions=["AXPress", "AXCancel"])
        separator.attrs["AXLabelValue"] = 0.0
        menu = FakeElement("AXMenu", children=[separator])
        app = FakeApp(menu_bar=FakeElement("AXMenuBar", children=[
            FakeElement("AXMenuBarItem", title="Edit", identifier="menu.edit",
                        actions=["AXPress"], children=[menu])]))
        report = run_audit(app)
        self.assertEqual(report["findings"], [])

    def test_title_bar_buttons_are_system_chrome(self):
        for subrole in ("AXCloseButton", "AXZoomButton", "AXMinimizeButton",
                        "AXFullScreenButton"):
            with self.subTest(subrole=subrole):
                chrome = FakeElement("AXButton", subrole=subrole, actions=["AXPress"])
                report = self.audit_one(chrome)
                self.assertEqual(report["findings"], [])
                self.assertEqual(report["summary"]["interactive"], 0)

    def test_scroll_bar_and_stepper_parts_are_the_controls(self):
        for subrole in ("AXIncrementArrow", "AXDecrementArrow", "AXIncrementPage",
                        "AXDecrementPage"):
            with self.subTest(subrole=subrole):
                part = FakeElement("AXButton", subrole=subrole, actions=["AXPress"])
                report = self.audit_one(part)
                self.assertEqual(report["findings"], [])
                self.assertEqual(report["summary"]["interactive"], 0)

    def test_unnameable_parts_need_a_label_not_an_identifier(self):
        segments = FakeElement("AXGroup", identifier="nav", description="Back and forward",
                               children=[
                                   FakeElement("AXButton", subrole="AXSegment", title="Back",
                                               actions=["AXPress"]),
                                   FakeElement("AXButton", subrole="AXSegment",
                                               actions=["AXPress"])])
        search = FakeElement("AXTextField", subrole="AXSearchField", identifier="search",
                             description="Search", value="", actions=["AXConfirm"],
                             children=[button(identifier=None, title="Search")])
        report = run_audit(FakeApp(windows=[window("W", segments, search)]))
        self.assertEqual(problems(report), [
            ("AXWindow[W]/AXGroup[Back and forward]/AXButton", ["no_label"]),
        ])

    def test_table_scoped_and_appkit_identifiers_never_collide(self):
        def table(name):
            return FakeElement("AXTable", identifier=name, children=[
                FakeElement("AXColumn", identifier="file"),
                FakeElement("AXDisclosureTriangle", identifier="NSOutlineViewDisclosureButtonKey",
                            description="Disclose", value=0, actions=["AXPress"])])
        report = run_audit(FakeApp(windows=[window("W", table("a"), table("b"))]))
        self.assertEqual(report["findings"], [])

    def test_non_interactive_ignored(self):
        for element in (FakeElement("AXStaticText", value="Hello"),
                        FakeElement("AXImage"),
                        FakeElement("AXScrollArea"),
                        FakeElement("AXSeparator"),
                        FakeElement("AXMenuItem", title=""),
                        FakeElement("AXCell"),
                        FakeElement("AXGroup", children=[FakeElement("AXStaticText")])):
            with self.subTest(role=element.attrs["AXRole"]):
                report = self.audit_one(element)
                self.assertEqual(report["findings"], [])
                self.assertEqual(report["summary"]["interactive"], 0)

    def test_secure_field_value_never_read(self):
        secret = "hunter2-do-not-print"
        for field in (FakeElement("AXTextField", subrole="AXSecureTextField",
                                  identifier="token", description="Token", value=secret,
                                  actions=["AXConfirm"]),
                      FakeElement("AXSecureTextField", value=secret, actions=["AXConfirm"])):
            with self.subTest(role=field.attrs["AXRole"]):
                report = self.audit_one(field)
                self.assertNotIn("AXValue", field.reads)
                self.assertNotIn(secret, json.dumps(report))
                self.assertNotIn(secret, ax_audit.human(report))
                for finding in report["findings"]:
                    self.assertNotIn("no_value", finding["problems"])
                    self.assertNotIn("value", finding)
        # The unlabelled one is still held to its label and identifier.
        self.assertEqual(problems(report), [("AXWindow[W]/AXGroup/AXSecureTextField",
                                             ["no_label", "no_identifier"])])


class GuardTests(unittest.TestCase):
    def test_depth_and_count_are_bounded(self):
        deep = button()
        for _ in range(80):
            deep = FakeElement("AXGroup", children=[deep])
        report = run_audit(FakeApp(windows=[window("W", deep)]), include_menus=False)
        self.assertTrue(any(t.startswith("depth") for t in report["truncated"]))
        with mock.patch.object(ax_audit, "pid_running", return_value=True):
            auditor = ax_audit.Auditor(FakeBackend(FakeApp(windows=[window(
                "W", *[button(identifier=f"b{i}") for i in range(50)])])), PID,
                include_menus=False, max_elements=10)
            report = auditor.run()
        self.assertEqual(report["summary"]["elements"], 10)
        self.assertTrue(any(t.startswith("elements") for t in report["truncated"]))

    def test_api_disabled_is_an_error(self):
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                self.assertRaises(ax_audit.AuditError) as refused:
            ax_audit.audit(FakeBackend(FakeApp(windows_error=ax_audit.AX_ERROR_API_DISABLED)),
                           PID)
        self.assertIn("-25211", str(refused.exception))

    def test_application_below_a_window_is_not_followed(self):
        # The shape audit-5 met live: a window whose children hand back the app
        # element, which held itself, until the element cap stopped the walk.
        app = FakeApp()
        app.element.kids = [app.element]
        main = window("Main", button(identifier="ok"), app.element)
        app.windows = [main]
        report = run_audit(app, include_menus=False)
        self.assertFalse(report["complete"])
        self.assertTrue(any(t.startswith("cycle") for t in report["truncated"]))
        self.assertEqual(report["summary"]["elements"], 2)
        self.assertEqual(report["findings"], [])

    def test_child_that_is_its_own_ancestor_is_not_followed(self):
        group = FakeElement("AXGroup")
        group.kids = [button(identifier="ok"), group]
        report = run_audit(FakeApp(windows=[window("Main", group)]), include_menus=False)
        self.assertFalse(report["complete"])
        self.assertTrue(any(t.startswith("cycle") for t in report["truncated"]))
        self.assertEqual(report["summary"]["elements"], 3)

    def test_windows_entry_that_is_not_a_window_is_skipped(self):
        app = FakeApp()
        app.windows = [app.element, window("Main", button(identifier="ok"))]
        report = run_audit(app, include_menus=False)
        self.assertEqual([w["title"] for w in report["windows"]], ["Main"])
        self.assertFalse(report["complete"])
        self.assertTrue(any(t.startswith("not a window") for t in report["truncated"]))

    def test_a_clean_walk_is_complete(self):
        report = run_audit(FakeApp(windows=[window("Main", button(identifier="ok"))]),
                           include_menus=False)
        self.assertTrue(report["complete"])
        self.assertEqual(report["truncated"], [])

    def test_fail_on_findings_fails_an_incomplete_walk(self):
        group = FakeElement("AXGroup")
        group.kids = [group]
        app = FakeApp(windows=[window("Main", group)])
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                contextlib.redirect_stdout(io.StringIO()):
            code = ax_audit.main(["--pid", str(PID), "--fail-on-findings"],
                                 backend_factory=lambda: FakeBackend(app))
        self.assertEqual(code, 1)


class CompareTests(unittest.TestCase):
    """`--compare`: the stability check across two launches (applescript-read-write 1.9)."""

    UUID_A = "11111111-2222-4333-8444-555555555555"
    UUID_B = "99999999-8888-4777-8666-555555555555"

    def report(self, *windows) -> dict:
        return run_audit(FakeApp(windows=list(windows)), include_menus=False)

    def test_each_window_lists_its_identifiers(self):
        report = self.report(window("Main", button(identifier="b"), button(identifier="a")))
        self.assertEqual(report["windows"][0]["identifiers"], ["a", "b"])

    def test_same_identifiers_are_stable(self):
        first = self.report(window("Main", button(identifier="pane.terminal.close")))
        second = self.report(window("Main", button(identifier="pane.terminal.close")))
        comparison = ax_audit.compare_reports(first, second)
        self.assertTrue(comparison["stable"])
        self.assertEqual(comparison["differences"], 0)
        self.assertEqual(comparison["windows"][0]["added"], [])
        self.assertEqual(comparison["windows"][0]["removed"], [])

    def test_a_changed_identifier_is_one_added_and_one_removed(self):
        first = self.report(window("Main", button(identifier=f"pane.{self.UUID_A}.close")))
        second = self.report(window("Main", button(identifier=f"pane.{self.UUID_B}.close")))
        comparison = ax_audit.compare_reports(first, second)
        self.assertFalse(comparison["stable"])
        self.assertEqual(comparison["differences"], 2)
        self.assertEqual(comparison["uuid_shaped"], 2)
        self.assertEqual(comparison["windows"][0]["added"], [f"pane.{self.UUID_B}.close"])
        self.assertEqual(comparison["windows"][0]["removed"], [f"pane.{self.UUID_A}.close"])

    def test_windows_are_matched_by_title_not_order(self):
        first = self.report(window("A", button(identifier="a")), window("B", button(identifier="b")))
        second = self.report(window("B", button(identifier="b")), window("A", button(identifier="a")))
        self.assertTrue(ax_audit.compare_reports(first, second)["stable"])

    def test_a_window_in_one_run_only_is_unmatched_not_a_difference(self):
        first = self.report(window("A", button(identifier="a")))
        second = self.report(window("A", button(identifier="a")), window("New", button(identifier="n")))
        comparison = ax_audit.compare_reports(first, second)
        self.assertEqual(comparison["differences"], 0)
        self.assertEqual(comparison["unmatched_current"], [{"kind": "window", "title": "New"}])
        self.assertFalse(comparison["stable"])

    def test_a_report_without_identifiers_is_refused(self):
        old = self.report(window("A", button(identifier="a")))
        del old["windows"][0]["identifiers"]
        with self.assertRaises(ax_audit.AuditError):
            ax_audit.compare_reports(old, self.report(window("A", button(identifier="a"))))

    def run_main(self, args, app=None) -> tuple[int, str]:
        out = io.StringIO()
        with mock.patch.object(ax_audit, "pid_running", return_value=True), \
                contextlib.redirect_stdout(out):
            code = ax_audit.main(args, backend_factory=lambda: FakeBackend(app or FakeApp()))
        return code, out.getvalue()

    def saved(self, report) -> str:
        import tempfile
        handle = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
        with handle:
            json.dump(report, handle)
        self.addCleanup(Path(handle.name).unlink)
        return handle.name

    def test_main_compares_a_live_run_with_a_saved_report(self):
        app = FakeApp(windows=[window("Main", button(identifier="tab-bar.select.notations-pane.preview"))])
        previous = self.saved(self.report(window("Main", button(identifier=f"tab-bar.select.{self.UUID_A}"))))
        code, out = self.run_main(["--pid", str(PID), "--json", "--compare", previous], app)
        self.assertEqual(code, 1)
        report = json.loads(out)
        self.assertEqual(report["compare"]["against"], previous)
        self.assertEqual(report["compare"]["differences"], 2)
        code, _ = self.run_main(["--pid", str(PID), "--compare", self.saved(json.loads(out))], app)
        self.assertEqual(code, 0)

    def test_main_compares_two_saved_reports(self):
        first = self.saved(self.report(window("Main", button(identifier="a"))))
        second = self.saved(self.report(window("Main", button(identifier="a"))))
        code, out = self.run_main(["--current", second, "--compare", first])
        self.assertEqual(code, 0)
        self.assertIn("compare: stable", out)

    def test_current_needs_compare(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as refused:
            ax_audit.main(["--current", "x.json"])
        self.assertEqual(refused.exception.code, 2)

    def test_an_unreadable_report_is_an_error(self):
        code, out = self.run_main(["--pid", str(PID), "--json", "--compare", "/nonexistent/report.json"])
        self.assertEqual(code, 2)
        self.assertFalse(json.loads(out)["ok"])


if __name__ == "__main__":
    unittest.main()
