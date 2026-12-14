#!/usr/bin/env python3
"""Audit one running app's accessibility tree: every interactive element must
carry a role, a label, an identifier, a readable value (where it has one) and
an action, and no identifier may repeat inside one window.

    /usr/bin/python3 ax_audit.py --pid N [--json] [--no-menus] [--fail-on-findings]
                                 [--compare PREVIOUS.json]
    python3 ax_audit.py --current CURRENT.json --compare PREVIOUS.json [--json]

Run it with /usr/bin/python3: only Apple's interpreter ships the PyObjC it binds
against. The app is named by **pid and nothing else**, because several copies
of one app (one per worktree) carry the same name, and anything that resolves
an app by name may pick the wrong one or bring it forward. Nothing here
activates the app or moves focus: it only reads attributes.

What is walked:

- every window in the app's `AXWindows`;
- every `AXWindow` among the app element's `AXChildren` that `AXWindows` left
  out (a non-activating panel can be missing from `AXWindows`), de-duplicated
  by element equality (`CFEqual`);
- the main menu bar (`AXMenuBar`) and the status item menus
  (`AXExtrasMenuBar`), unless `--no-menus`. Their menus are walked through
  `AXChildren` without opening them; asking a menu for its children makes
  AppKit send `menuNeedsUpdate:` to its delegate, so a dynamic menu rebuilds
  itself as a side effect. The Apple menu (the first menu bar item, titled
  "Apple") is the system's and is skipped, as are separators.

The window server's list (`CGWindowListCopyWindowInfo` with
`kCGWindowListOptionAll`) is read too: a window of the pid that it lists and
that no walked window matches (by frame) is reported under
`unreached_windows`, so a window the accessibility API cannot reach is named
rather than silently missing. A window sunk behind the desktop by quiet
presentation is still in `AXWindows` and is walked like any other; the report
says it was off screen.

A walk that cannot finish is reported, never passed off as a clean one: it
stops at `MAX_ELEMENTS` elements and `MAX_DEPTH` levels, and it never follows
a child that is one of its own ancestors or an `AXApplication` below a window
(an app whose accessibility server answers badly has handed back the app
element as a window's child, and the walk then went round the same element
until the element cap stopped it). An `AXWindows` entry that is not an
`AXWindow` is skipped the same way. Each is a `truncated` reason, and
`complete` is false whenever there is one; `--fail-on-findings` fails an
incomplete walk too, because its findings are only the part it reached.

A secure text field's `AXValue` is never asked for: the role and subrole are
checked first, and a secure field is checked for its label and identifier only.
No element's value is ever printed.

Each window's entry lists the identifiers it carries (`identifiers`, sorted;
the same set the duplicate check reads, so a table column's key and AppKit's
own names are left out). That is what the stability check reads:
`--compare PREVIOUS.json` matches this run's windows with a saved report's (by
kind and title, the n-th of a title with the n-th) and reports, per window, the
identifiers present in one run and absent in the other. Run it after
relaunching the app on the same data and reopening the same windows: any
difference is an identifier a script cannot rely on (a per-launch `UUID()` in
an identifier, applescript-read-write 1.9). Changed identifiers that carry a
UUID are counted apart (`uuid_shaped`), since that is the usual cause. A window
in only one of the two runs is listed as unmatched, never counted as
identifiers that vanished. `--current CURRENT.json` compares two saved reports
without auditing anything.

Exit codes: 0 for a completed audit (findings or not), 1 with
`--fail-on-findings` when there are findings, 1 with `--compare` when any
matched window's identifiers differ or a window is unmatched, 2 when the audit
could not run (a pid that is not running, accessibility not granted, the API
refusing, a report to compare that cannot be read or has no identifiers).

The walking logic runs over the `AXBackend` protocol, so the tests drive an
in-memory tree with no PyObjC and no running app (`ax_audit_test.py`).
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from typing import Any, Protocol

MAX_DEPTH = 60
MAX_ELEMENTS = 20000
MESSAGING_TIMEOUT = 2.0

# AXError codes the walk distinguishes.
AX_SUCCESS = 0
AX_ERROR_INVALID_ELEMENT = -25202
AX_ERROR_CANNOT_COMPLETE = -25204
AX_ERROR_ATTRIBUTE_UNSUPPORTED = -25205
AX_ERROR_API_DISABLED = -25211
AX_ERROR_NO_VALUE = -25212

# The window server's layers at and above the main menu bar's (24; status
# items are 25) are the menu bar and status items, which the menu bar walk
# covers.
MENU_BAR_LAYER = 24

INTERACTIVE_ROLES = frozenset({
    "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton",
    "AXMenuItem", "AXMenuBarItem", "AXTextField", "AXTextArea",
    "AXSecureTextField", "AXSlider", "AXComboBox", "AXLink",
    "AXDisclosureTriangle", "AXIncrementor", "AXColorWell", "AXDateField",
    "AXStepper",
})
INTERACTIVE_SUBROLES = frozenset({"AXSecureTextField", "AXSearchField"})

# Roles whose state is their value: it must be readable.
VALUE_ROLES = frozenset({
    "AXCheckBox", "AXRadioButton", "AXSlider", "AXTextField", "AXTextArea",
    "AXComboBox", "AXPopUpButton", "AXIncrementor",
})

SECURE = "AXSecureTextField"

# AppKit's own title-bar buttons. No app makes or names them, and every
# assistive client addresses them by subrole, which AppKit always sets, so
# they are system chrome, never one of the app's unnamed controls.
WINDOW_BUTTON_SUBROLES = frozenset({
    "AXCloseButton", "AXZoomButton", "AXMinimizeButton", "AXFullScreenButton",
})

# The arrows and page areas AppKit draws inside a scroll bar or a stepper. They
# are parts of that control, which is the element that carries its value, and no
# app can name them, so they are not controls of their own here either.
CONTROL_PART_SUBROLES = frozenset({
    "AXIncrementArrow", "AXDecrementArrow", "AXIncrementPage", "AXDecrementPage",
})

# Parts AppKit synthesizes inside a control the app names: a segmented
# control's segments, and the search and cancel buttons inside a search field.
# No API gives them identifiers of their own; they are addressed as the named
# control's part, by label, so they need a label but no identifier.
SEGMENT_SUBROLE = "AXSegment"

# Identifiers that are not window-wide addresses (see `_walk`).
TABLE_SCOPED_ROLES = frozenset({"AXColumn"})
APPKIT_IDENTIFIERS = frozenset({"NSOutlineViewDisclosureButtonKey"})
UNNAMEABLE_PART_PARENT_SUBROLES = frozenset({"AXSearchField"})
FLOATING_SUBROLES = frozenset({"AXFloatingWindow", "AXSystemFloatingWindow"})

PROBLEMS = ("no_role", "no_label", "no_identifier", "no_value", "no_action",
            "duplicate_identifier")


class AuditError(Exception):
    """The audit could not run; the message says why."""


class AXBackend(Protocol):
    """What the walk needs from the accessibility API."""

    def is_trusted(self) -> bool: ...

    def screen_locked(self) -> bool: ...

    def application(self, pid: int) -> Any: ...

    def copy_attribute(self, element: Any, name: str) -> tuple[int, Any]: ...

    def attribute(self, element: Any, name: str) -> Any: ...

    def attribute_names(self, element: Any) -> list[str]: ...

    def action_names(self, element: Any) -> list[str]: ...

    def children(self, element: Any) -> list[Any]: ...

    def same(self, a: Any, b: Any) -> bool: ...

    def frame(self, element: Any) -> list[float] | None: ...

    def window_server_windows(self, pid: int) -> list[dict]: ...


def text(value: Any) -> str | None:
    """A non-empty string, or None."""
    if value is None:
        return None
    value = str(value).strip()
    return value or None


# --------------------------------------------------------------------------
# The real backend: PyObjC under /usr/bin/python3
# --------------------------------------------------------------------------

class PyObjCBackend:
    """HIServices bound by signature out of the ApplicationServices umbrella,
    as Scripts/dev.py's AX driver does: /usr/bin/python3's PyObjC does not wrap
    them. Imported only when the audit runs against a real app."""

    def __init__(self) -> None:
        import objc  # noqa: PLC0415
        from Foundation import NSBundle  # noqa: PLC0415

        self._ax: dict[str, Any] = {}
        objc.loadBundleFunctions(
            NSBundle.bundleWithPath_(
                "/System/Library/Frameworks/ApplicationServices.framework"),
            self._ax,
            [("AXIsProcessTrusted", b"Z"),
             ("AXUIElementCreateApplication", b"@i"),
             ("AXUIElementCreateSystemWide", b"@"),
             ("AXUIElementSetMessagingTimeout", b"i@f"),
             ("AXUIElementCopyAttributeValue", b"i@@o^@"),
             ("AXUIElementCopyAttributeNames", b"i@o^@"),
             ("AXUIElementCopyActionNames", b"i@o^@"),
             ("AXValueGetValue", b"Z@io^{CGRect={CGPoint=dd}{CGSize=dd}}")])
        # Globally for this process, so a hung app cannot hang the audit.
        self._ax["AXUIElementSetMessagingTimeout"](
            self._ax["AXUIElementCreateSystemWide"](), MESSAGING_TIMEOUT)

    def is_trusted(self) -> bool:
        return bool(self._ax["AXIsProcessTrusted"]())

    def screen_locked(self) -> bool:
        import Quartz  # noqa: PLC0415
        session = Quartz.CGSessionCopyCurrentDictionary() or {}
        return bool(session.get("CGSSessionScreenIsLocked", False))

    def application(self, pid: int) -> Any:
        app = self._ax["AXUIElementCreateApplication"](pid)
        self._ax["AXUIElementSetMessagingTimeout"](app, MESSAGING_TIMEOUT)
        return app

    def copy_attribute(self, element: Any, name: str) -> tuple[int, Any]:
        err, value = self._ax["AXUIElementCopyAttributeValue"](element, name, None)
        return int(err), value

    def attribute(self, element: Any, name: str) -> Any:
        err, value = self.copy_attribute(element, name)
        return value if err == AX_SUCCESS else None

    def attribute_names(self, element: Any) -> list[str]:
        err, names = self._ax["AXUIElementCopyAttributeNames"](element, None)
        return [str(n) for n in (names or [])] if err == AX_SUCCESS else []

    def action_names(self, element: Any) -> list[str]:
        err, names = self._ax["AXUIElementCopyActionNames"](element, None)
        return [str(n) for n in (names or [])] if err == AX_SUCCESS else []

    def children(self, element: Any) -> list[Any]:
        return list(self.attribute(element, "AXChildren") or [])

    def same(self, a: Any, b: Any) -> bool:
        # PyObjC compares CF objects with isEqual:, which is CFEqual.
        return a == b

    def frame(self, element: Any) -> list[float] | None:
        value = self.attribute(element, "AXFrame")
        if value is None:
            return None
        ok, rect = self._ax["AXValueGetValue"](value, 3, None)  # kAXValueCGRectType
        if not ok:
            return None
        return [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height]

    def window_server_windows(self, pid: int) -> list[dict]:
        import Quartz  # noqa: PLC0415
        infos = Quartz.CGWindowListCopyWindowInfo(
            Quartz.kCGWindowListOptionAll, Quartz.kCGNullWindowID) or []
        out = []
        for info in infos:
            if info.get("kCGWindowOwnerPID") != pid:
                continue
            bounds = info.get("kCGWindowBounds") or {}
            out.append({
                "number": int(info.get("kCGWindowNumber", 0)),
                "title": text(info.get("kCGWindowName")),
                "layer": int(info.get("kCGWindowLayer", 0)),
                "onscreen": bool(info.get("kCGWindowIsOnscreen", False)),
                "bounds": [float(bounds.get("X", 0)), float(bounds.get("Y", 0)),
                           float(bounds.get("Width", 0)), float(bounds.get("Height", 0))],
            })
        return out


# --------------------------------------------------------------------------
# The audit, over any backend
# --------------------------------------------------------------------------

def pid_running(pid: int) -> bool:
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def frames_match(a: list[float] | None, b: list[float] | None) -> bool:
    if not a or not b:
        return False
    return all(abs(x - y) <= 1.0 for x, y in zip(a, b))


class Auditor:
    def __init__(self, backend: AXBackend, pid: int, include_menus: bool = True,
                 max_depth: int = MAX_DEPTH, max_elements: int = MAX_ELEMENTS) -> None:
        self.ax = backend
        self.pid = pid
        self.include_menus = include_menus
        self.max_depth = max_depth
        self.max_elements = max_elements
        self.total = 0
        self.interactive = 0
        self.truncated: list[str] = []
        self.findings: list[dict] = []

    # -- what an element is -------------------------------------------------

    def role(self, el: Any) -> str | None:
        return text(self.ax.attribute(el, "AXRole"))

    def subrole(self, el: Any) -> str | None:
        return text(self.ax.attribute(el, "AXSubrole"))

    def label(self, el: Any) -> str | None:
        for name in ("AXTitle", "AXDescription", "AXLabelValue"):
            value = self.ax.attribute(el, name)
            # AppKit answers every menu item's AXLabelValue with the number
            # 0.0, which is no label: read as one, it made each separator a
            # menu item called "0.0" with no identifier.
            if not isinstance(value, str):
                continue
            found = text(value)
            if found:
                return found
        title_element = self.ax.attribute(el, "AXTitleUIElement")
        if title_element is not None:
            found = (text(self.ax.attribute(title_element, "AXTitle"))
                     or text(self.ax.attribute(title_element, "AXValue")))
            if found:
                return found
        for name in ("AXPlaceholderValue", "AXHelp"):
            found = text(self.ax.attribute(el, name))
            if found:
                return found
        return None

    @staticmethod
    def is_secure(role: str | None, subrole: str | None) -> bool:
        return role == SECURE or subrole == SECURE

    def is_separator(self, el: Any, role: str | None, label: str | None) -> bool:
        if role == "AXSeparator" or self.subrole(el) == "AXSeparator":
            return True
        return role == "AXMenuItem" and not label and not self.ax.children(el)

    def is_interactive(self, el: Any, role: str | None, subrole: str | None,
                       actions: list[str]) -> bool:
        if subrole in WINDOW_BUTTON_SUBROLES or subrole in CONTROL_PART_SUBROLES:
            return False
        if role is None:
            # Without a role nothing says what it is; an element that answers
            # actions is one somebody can operate, and so needs a role.
            return bool(actions)
        if role in INTERACTIVE_ROLES or subrole in INTERACTIVE_SUBROLES:
            return True
        if role == "AXCell" and actions:
            return True
        return False

    def value_readable(self, el: Any, role: str) -> bool:
        if self.ax.attribute(el, "AXValue") is not None:
            return True
        return role == "AXPopUpButton" and text(self.ax.attribute(el, "AXTitle")) is not None

    # -- the walk -----------------------------------------------------------

    def segment(self, role: str | None, label: str | None, identifier: str | None) -> str:
        name = label or identifier
        return f"{role or '?'}[{name}]" if name else (role or "?")

    def walk_root(self, root: Any, window_title: str, kind: str, root_segment: str,
                  skip_apple_menu: bool = False) -> dict:
        start_total = self.total
        start_findings = len(self.findings)
        identifiers: dict[str, list[dict]] = {}
        self._walk(root, 0, root_segment, window_title, identifiers, skip_apple_menu,
                   is_root=True)
        for identifier, seen in identifiers.items():
            if len(seen) < 2:
                continue
            first = seen[0]
            self.findings.append({
                "window": window_title, "path": first["path"], "role": first["role"],
                "subrole": first["subrole"], "identifier": identifier,
                "label": first["label"], "problems": ["duplicate_identifier"],
                "count": len(seen), "paths": [s["path"] for s in seen],
            })
        return {"title": window_title, "kind": kind,
                "elements": self.total - start_total,
                "findings": len(self.findings) - start_findings,
                "identifiers": sorted(identifiers)}

    def _walk(self, el: Any, depth: int, path: str, window_title: str,
              identifiers: dict[str, list[dict]], skip_apple_menu: bool,
              is_root: bool = False, parent_subrole: str | None = None,
              ancestors: list[Any] | None = None) -> None:
        if ancestors is None:
            ancestors = []
        if self.total >= self.max_elements:
            if not any(t.startswith("elements") for t in self.truncated):
                self.truncated.append(f"elements: stopped at {self.max_elements}")
            return
        self.total += 1
        role = self.role(el)
        subrole = self.subrole(el)
        identifier = text(self.ax.attribute(el, "AXIdentifier"))
        label = self.label(el)
        if not is_root:
            path = f"{path}/{self.segment(role, label, identifier)}"

        # A column's identifier is its table's key for it, scoped to that
        # table, and AppKit names every row's disclosure triangle the same:
        # neither is a window-wide address, so neither can collide.
        if identifier and role not in TABLE_SCOPED_ROLES and identifier not in APPKIT_IDENTIFIERS:
            identifiers.setdefault(identifier, []).append(
                {"path": path, "role": role, "subrole": subrole, "label": label})

        if not is_root and not self.is_separator(el, role, label):
            actions = self.ax.action_names(el)
            if self.is_interactive(el, role, subrole, actions):
                self.interactive += 1
                problems = []
                if role is None:
                    problems.append("no_role")
                if label is None:
                    problems.append("no_label")
                unnameable_part = (subrole == SEGMENT_SUBROLE
                                   or parent_subrole in UNNAMEABLE_PART_PARENT_SUBROLES)
                if identifier is None and not unnameable_part:
                    problems.append("no_identifier")
                # The secure check comes first, so a secure field's AXValue is
                # never asked for at all.
                if (role in VALUE_ROLES and not self.is_secure(role, subrole)
                        and not self.value_readable(el, role)):
                    problems.append("no_value")
                if role is not None and not actions:
                    problems.append("no_action")
                if problems:
                    self.findings.append({
                        "window": window_title, "path": path, "role": role,
                        "subrole": subrole, "identifier": identifier, "label": label,
                        "problems": problems,
                    })

        kids = self.ax.children(el)
        if depth >= self.max_depth:
            if kids:
                self.truncated.append(f"depth: {path} is deeper than {self.max_depth}")
            return
        lineage = ancestors + [el]
        for index, kid in enumerate(kids):
            if skip_apple_menu and index == 0 and text(self.ax.attribute(kid, "AXTitle")) == "Apple":
                continue
            if self.loops_back(kid, lineage):
                self.truncated.append(
                    f"cycle: {path} has a child that leads back up the tree "
                    f"({self.role(kid) or '?'}); not followed")
                continue
            self._walk(kid, depth + 1, path, window_title, identifiers, False,
                       parent_subrole=subrole, ancestors=lineage)

    def loops_back(self, kid: Any, lineage: list[Any]) -> bool:
        """Whether walking into `kid` would go round: it is the application
        element (which holds every window, so nothing below a window can
        contain it) or one of the elements already on the path to it."""
        if self.role(kid) == "AXApplication":
            return True
        return any(self.ax.same(kid, seen) for seen in lineage)

    # -- the app ------------------------------------------------------------

    def windows(self, app: Any) -> list[tuple[Any, str]]:
        err, found = self.ax.copy_attribute(app, "AXWindows")
        if err == AX_ERROR_API_DISABLED:
            raise AuditError("the accessibility API is disabled (-25211): the screen is "
                             "locked, or this process is not allowed to use it")
        if err in (AX_ERROR_ATTRIBUTE_UNSUPPORTED, AX_ERROR_NO_VALUE):
            found = []
        elif err == AX_ERROR_INVALID_ELEMENT:
            raise AuditError(f"pid {self.pid} has no accessibility element (-25202); "
                             "it may have exited")
        elif err != AX_SUCCESS:
            raise AuditError(f"the accessibility API refused AXWindows for pid "
                             f"{self.pid} with {err}")
        listed = list(found or [])
        out: list[tuple[Any, str]] = []
        for window in listed:
            role = self.role(window)
            if role != "AXWindow":
                self.truncated.append(
                    f"not a window: AXWindows listed a {role or 'role-less'} element; "
                    "not walked")
                continue
            kind = "panel" if self.subrole(window) in FLOATING_SUBROLES else "window"
            out.append((window, kind))
        for child in self.ax.children(app):
            if self.role(child) != "AXWindow":
                continue
            if any(self.ax.same(child, w) for w, _ in out):
                continue
            out.append((child, "panel"))
        return out

    def run(self) -> dict:
        app = self.ax.application(self.pid)
        report_windows = []
        walked_frames = []
        server = self.ax.window_server_windows(self.pid)
        for window, kind in self.windows(app):
            title = text(self.ax.attribute(window, "AXTitle")) or "(untitled)"
            frame = self.ax.frame(window)
            walked_frames.append(frame)
            entry = self.walk_root(window, title, kind, f"AXWindow[{title}]")
            match = next((s for s in server if frames_match(frame, s["bounds"])), None)
            entry["onscreen"] = None if match is None else match["onscreen"]
            report_windows.append(entry)
        if self.include_menus:
            for name, title, kind in (("AXMenuBar", "menu bar", "menu bar"),
                                      ("AXExtrasMenuBar", "status menu", "status menu")):
                bar = self.ax.attribute(app, name)
                if bar is None:
                    continue
                report_windows.append(self.walk_root(
                    bar, title, kind, name, skip_apple_menu=(name == "AXMenuBar")))
        unreached = [
            s for s in server
            if s["layer"] < MENU_BAR_LAYER and s["bounds"][2] > 1 and s["bounds"][3] > 1
            and not any(frames_match(f, s["bounds"]) for f in walked_frames)
        ]
        by_problem = {p: 0 for p in PROBLEMS}
        for finding in self.findings:
            for problem in finding["problems"]:
                by_problem[problem] += 1
        return {
            "ok": True,
            "complete": not self.truncated,
            "pid": self.pid,
            "windows": report_windows,
            "unreached_windows": unreached,
            "findings": self.findings,
            "truncated": self.truncated,
            "summary": {"elements": self.total, "interactive": self.interactive,
                        "findings": len(self.findings),
                        "unreached_windows": len(unreached),
                        "by_problem": {k: v for k, v in by_problem.items() if v}},
        }


def audit(backend: AXBackend, pid: int, include_menus: bool = True) -> dict:
    """The report for `pid`; raises AuditError when the audit cannot run."""
    if not pid_running(pid):
        raise AuditError(f"pid {pid} is not running")
    if not backend.is_trusted():
        raise AuditError("this process is not trusted for accessibility "
                         "(AXIsProcessTrusted is false): grant the terminal running it "
                         "Accessibility in System Settings > Privacy & Security")
    if backend.screen_locked():
        # A locked session answers AXWindows with one AXApplication stub per
        # window (Finder's too), so the walk would reach no window and report
        # an incomplete audit that reads like the app's fault.
        raise AuditError("the screen is locked: the accessibility API lists no "
                         "windows while it is, so nothing can be audited; unlock "
                         "the Mac and run the audit again")
    return Auditor(backend, pid, include_menus).run()


# --------------------------------------------------------------------------
# Stability: two runs compared
# --------------------------------------------------------------------------

UUID_PATTERN = re.compile(
    r"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}")


def window_keys(windows: list[dict]) -> list[tuple[str, str, int]]:
    """Each window's key, `(kind, title, n)`: the n-th window of that kind and
    title, so two windows that share a title are matched in order."""
    seen: dict[tuple[str, str], int] = {}
    keys = []
    for window in windows:
        base = (window["kind"], window["title"])
        n = seen.get(base, 0)
        seen[base] = n + 1
        keys.append((base[0], base[1], n))
    return keys


def compare_reports(previous: dict, current: dict) -> dict:
    """Which identifiers each window gained and lost between `previous` and
    `current`. Raises AuditError when either report has no per-window
    identifiers to compare (one written before they were recorded)."""
    for name, report in (("previous", previous), ("current", current)):
        if any("identifiers" not in w for w in report.get("windows", [])):
            raise AuditError(f"the {name} report has windows without identifiers; "
                             "re-run the audit that wrote it")
    before = dict(zip(window_keys(previous["windows"]), previous["windows"]))
    after = dict(zip(window_keys(current["windows"]), current["windows"]))
    windows = []
    differences = 0
    uuid_shaped = 0
    for key, window in after.items():
        if key not in before:
            continue
        old, new = set(before[key]["identifiers"]), set(window["identifiers"])
        added, removed = sorted(new - old), sorted(old - new)
        changed = added + removed
        differences += len(changed)
        uuid_shaped += sum(1 for i in changed if UUID_PATTERN.search(i))
        windows.append({"kind": key[0], "title": key[1], "identifiers": len(new),
                        "added": added, "removed": removed})

    def describe(key: tuple[str, str, int]) -> dict:
        return {"kind": key[0], "title": key[1]}

    unmatched_previous = [describe(k) for k in before if k not in after]
    unmatched_current = [describe(k) for k in after if k not in before]
    return {"windows": windows, "differences": differences, "uuid_shaped": uuid_shaped,
            "unmatched_previous": unmatched_previous,
            "unmatched_current": unmatched_current,
            "stable": differences == 0 and not unmatched_previous and not unmatched_current}


def human_compare(comparison: dict) -> str:
    lines = [f"compare: {comparison['differences']} identifier differences "
             f"({comparison['uuid_shaped']} carry a UUID) in {len(comparison['windows'])} "
             f"matched windows"]
    for window in comparison["windows"]:
        lines.append(f"  {window['kind']} \"{window['title']}\": {window['identifiers']} "
                     f"identifiers, +{len(window['added'])} -{len(window['removed'])}")
        lines.extend(f"    + {i}" for i in window["added"])
        lines.extend(f"    - {i}" for i in window["removed"])
    for window in comparison["unmatched_previous"]:
        lines.append(f"  only in the previous run: {window['kind']} \"{window['title']}\"")
    for window in comparison["unmatched_current"]:
        lines.append(f"  only in this run: {window['kind']} \"{window['title']}\"")
    lines.append("compare: stable" if comparison["stable"] else "compare: NOT STABLE")
    return "\n".join(lines)


def load_report(path: str) -> dict:
    try:
        with open(path, encoding="utf-8") as handle:
            report = json.load(handle)
    except (OSError, ValueError) as error:
        raise AuditError(f"cannot read the report {path}: {error}") from error
    if not isinstance(report, dict) or not report.get("ok") or "windows" not in report:
        raise AuditError(f"{path} is not a completed audit report")
    return report


# --------------------------------------------------------------------------
# Output
# --------------------------------------------------------------------------

def human(report: dict) -> str:
    summary = report["summary"]
    lines = [f"pid {report['pid']}: {len(report['windows'])} windows, "
             f"{summary['elements']} elements ({summary['interactive']} interactive), "
             f"{summary['findings']} findings"]
    for window in report["windows"]:
        where = "" if window.get("onscreen") is not False else ", off screen"
        lines.append(f"  {window['kind']} \"{window['title']}\": {window['elements']} "
                     f"elements, {window['findings']} findings{where}")
    for window in report["unreached_windows"]:
        lines.append(f"  unreached: window server window {window['number']} "
                     f"\"{window['title'] or ''}\" layer {window['layer']} "
                     f"at {window['bounds']}")
    for reason in report["truncated"]:
        lines.append(f"  truncated: {reason}")
    if not report.get("complete", True):
        lines.append("  INCOMPLETE: the walk was cut short, so these findings are only "
                     "the part it reached")
    if report["findings"]:
        lines.append("findings:")
        for f in report["findings"]:
            extra = f" x{f['count']}" if "count" in f else ""
            lines.append(f"  [{', '.join(f['problems'])}{extra}] {f['window']}: {f['path']}"
                         f"  (identifier {f['identifier'] or '-'}, label {f['label'] or '-'})")
    if summary["by_problem"]:
        lines.append("by problem: " + ", ".join(f"{k} {v}" for k, v in summary["by_problem"].items()))
    return "\n".join(lines)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="ax_audit.py",
        description="Audit a running app's accessibility tree, by pid.")
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--pid", type=int,
                        help="the process to audit; never an app name")
    target.add_argument("--current", metavar="REPORT.json",
                        help="a saved report to compare instead of auditing "
                             "(needs --compare)")
    parser.add_argument("--json", action="store_true", help="print the report as JSON")
    menus = parser.add_mutually_exclusive_group()
    menus.add_argument("--include-menus", dest="menus", action="store_true", default=True,
                       help="walk the menu bar and the status item menus (the default)")
    menus.add_argument("--no-menus", dest="menus", action="store_false",
                       help="leave the menu bars out (walking a menu fires its "
                            "delegate's menuNeedsUpdate:)")
    parser.add_argument("--fail-on-findings", action="store_true",
                        help="exit 1 when the audit has findings or the walk was "
                             "cut short")
    parser.add_argument("--compare", metavar="PREVIOUS.json",
                        help="compare each window's identifiers with a saved report's "
                             "(the --json output of an earlier run) and exit 1 when "
                             "any differ")
    return parser


def main(argv: list[str] | None = None, backend_factory=PyObjCBackend) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.current and not args.compare:
        parser.error("--current needs --compare")
    try:
        if args.current:
            report = load_report(args.current)
        else:
            if not pid_running(args.pid):
                raise AuditError(f"pid {args.pid} is not running")
            report = audit(backend_factory(), args.pid, include_menus=args.menus)
        if args.compare:
            report["compare"] = compare_reports(load_report(args.compare), report)
            report["compare"]["against"] = args.compare
    except AuditError as error:
        if args.json:
            print(json.dumps({"ok": False, "error": str(error)}))
        else:
            print(f"error: {error}", file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print(human(report))
        if "compare" in report:
            print(human_compare(report["compare"]))
    if args.fail_on_findings and (report["findings"] or not report["complete"]):
        return 1
    if "compare" in report and not report["compare"]["stable"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
