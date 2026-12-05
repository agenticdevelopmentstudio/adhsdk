#!/usr/bin/env python3
"""Checks `.sharedbuilds.json`, the file that tells `sharedbuilds` how to build this repo.

`sharedbuilds` builds one commit of this repo once and shares the build with
every project that pins the commit. It checks the file's shape itself; what it
cannot know is whether the file is still true of this repo. These tests are
that half: every path the file names exists, the scheme is a target of the
project, the commands run scripts that exist, and the package globs match the
packages that build a `dist` and no others.

Two packages build no `dist` and are left out of the globs on purpose:
`@adh-sdk/adh-api-types` (its build generates into `src`) and
`@adh-sdk/adh-site-config` (content only). A new package that builds no `dist`
must be left out the same way, and this file says so when it is not.

Run: python3 tools/sharedbuilds_declaration_test.py
"""
from __future__ import annotations

import copy
import glob
import json
import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILE = ROOT / ".sharedbuilds.json"
PREPARE = "packages/apple/AgenticDeveloperHubClient/scripts/generate.py"
WEB = "packages/web"
# The seven parts criterion 2.1 of the sharedbuilds contract asks this file to name.
PARTS = ("prepare step", "project", "scheme", "build flags", "web workspace",
         "install command", "build command")


def load() -> dict:
    return json.loads(FILE.read_text(encoding="utf-8"))


def missing_parts(declaration: dict) -> list[str]:
    """The parts of PARTS that `declaration` does not name, in PARTS' order."""
    apple = declaration.get("apple") or {}
    web = declaration.get("web") or {}
    named = {
        "prepare step": any(PREPARE in argv for argv in apple.get("prepare") or []),
        "project": bool(apple.get("project")),
        "scheme": bool(apple.get("scheme")),
        "build flags": bool(apple.get("flags")),
        "web workspace": web.get("directory") == WEB,
        "install command": bool(web.get("install")),
        "build command": bool(web.get("build")),
    }
    return [part for part in PARTS if not named[part]]


def matched_folders(web: dict) -> set[str]:
    """The package folders the declared globs match, relative to the workspace:
    the tool's own rule (each glob is relative to `directory`, and a match
    counts when it is a folder holding a package.json)."""
    directory = ROOT / web["directory"]
    found = set()
    for pattern in web["packages"]:
        for match in glob.glob(os.path.join(glob.escape(str(directory)), pattern)):
            folder = Path(match)
            if folder.is_dir() and (folder / "package.json").is_file():
                found.add(folder.relative_to(directory).as_posix())
    return found


def workspace_folders() -> set[str]:
    """Every package folder of the pnpm workspace, relative to it."""
    directory = ROOT / WEB
    text = (directory / "pnpm-workspace.yaml").read_text(encoding="utf-8")
    block = text.split("packages:", 1)[1]
    patterns = []
    for line in block.splitlines()[1:]:
        entry = re.match(r"\s+-\s+['\"]?([^'\"#]+?)['\"]?\s*$", line)
        if entry is None:
            if line.strip():
                break
            continue
        patterns.append(entry.group(1))
    found = set()
    for pattern in patterns:
        for folder in directory.glob(pattern.removeprefix("./")):
            if folder.is_dir() and (folder / "package.json").is_file():
                found.add(folder.relative_to(directory).as_posix())
    return found


def exports_dist(folder: str, output: str) -> bool:
    """Whether the package's package.json points any entry at its `output` folder."""
    data = json.loads((ROOT / WEB / folder / "package.json").read_text(encoding="utf-8"))
    hits = []

    def walk(value) -> None:
        if isinstance(value, str):
            hits.append(value.removeprefix("./").split("/")[0] == output)
        elif isinstance(value, dict):
            for inner in value.values():
                walk(inner)

    for key in ("main", "module", "types", "exports", "bin"):
        if key in data:
            walk(data[key])
    return any(hits)


class TheFile(unittest.TestCase):
    def test_is_at_the_repo_root_and_is_json(self):
        self.assertTrue(FILE.is_file(), f"{FILE} is missing")
        self.assertEqual(load()["version"], 1)

    @unittest.skipUnless((ROOT / ".git").exists() and shutil.which("git"), "not a git checkout")
    def test_is_tracked_by_git(self):
        # an untracked or ignored file is in no commit, and a build reads the commit
        result = subprocess.run(
            ["git", "-C", str(ROOT), "ls-files", "--error-unmatch", FILE.name],
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_names_every_part(self):
        self.assertEqual(missing_parts(load()), [])

    def test_a_file_missing_any_one_part_is_caught(self):
        removals = {
            "prepare step": ("apple", "prepare"), "project": ("apple", "project"),
            "scheme": ("apple", "scheme"), "build flags": ("apple", "flags"),
            "web workspace": ("web", "directory"), "install command": ("web", "install"),
            "build command": ("web", "build"),
        }
        self.assertEqual(set(removals), set(PARTS))
        for part, (kind, key) in removals.items():
            with self.subTest(part=part):
                broken = copy.deepcopy(load())
                del broken[kind][key]
                self.assertEqual(missing_parts(broken), [part])

    def test_a_prepare_step_at_another_path_is_caught(self):
        broken = copy.deepcopy(load())
        broken["apple"]["prepare"] = [["python3", "scripts/generate.py"]]
        self.assertEqual(missing_parts(broken), ["prepare step"])

    def test_a_web_workspace_at_another_path_is_caught(self):
        broken = copy.deepcopy(load())
        broken["web"]["directory"] = "packages/site"
        self.assertEqual(missing_parts(broken), ["web workspace"])


class Apple(unittest.TestCase):
    def setUp(self):
        self.apple = load()["apple"]

    def test_the_prepare_step_is_generate_py_and_it_exists(self):
        self.assertEqual(self.apple["prepare"], [["python3", PREPARE]])
        self.assertTrue((ROOT / PREPARE).is_file(), f"{PREPARE} is missing")

    def test_the_project_exists(self):
        project = self.apple["project"]
        self.assertTrue(project.endswith(".xcodeproj"), project)
        self.assertNotIn("workspace", self.apple)
        self.assertTrue((ROOT / project / "project.pbxproj").is_file(),
                        f"{project}/project.pbxproj is missing")

    def test_the_scheme_is_a_target_of_the_project(self):
        # the scheme is not a shared .xcscheme: xcodebuild makes it from the target
        scheme = self.apple["scheme"]
        self.assertTrue(scheme)
        pbxproj = (ROOT / self.apple["project"] / "project.pbxproj").read_text(encoding="utf-8")
        self.assertRegex(pbxproj, r"\bname = %s;" % re.escape(scheme))

    def test_the_build_flags(self):
        flags = self.apple["flags"]
        self.assertIn("-skipPackagePluginValidation", flags)
        self.assertIn("-skipMacroValidation", flags)
        # the tool chooses these four itself; a declared one would fight it
        for owned in ("-configuration", "-destination", "-derivedDataPath", "-scheme"):
            self.assertNotIn(owned, flags)


class Web(unittest.TestCase):
    def setUp(self):
        self.web = load()["web"]
        self.package = json.loads((ROOT / WEB / "package.json").read_text(encoding="utf-8"))

    def test_the_workspace_is_packages_web_and_it_exists(self):
        self.assertEqual(self.web["directory"], WEB)
        self.assertTrue((ROOT / WEB / "pnpm-workspace.yaml").is_file())
        self.assertTrue((ROOT / WEB / "pnpm-lock.yaml").is_file())

    def test_the_install_command(self):
        self.assertEqual(self.web["install"], ["pnpm", "install", "--frozen-lockfile"])

    def test_the_build_command_runs_a_script_the_workspace_has(self):
        build = self.web["build"]
        self.assertEqual(build[:2], ["pnpm", "run"])
        self.assertIn(build[2], self.package["scripts"])

    def test_it_links_no_family_repo(self):
        self.assertFalse(self.web.get("nested"))
        self.assertFalse((ROOT / "external").exists(), "adhsdk gained an external/ folder")

    def test_the_globs_match_the_packages_that_build_a_dist_and_no_others(self):
        output = self.web["output"]
        self.assertEqual(output, "dist")
        matched = matched_folders(self.web)
        everything = workspace_folders()
        self.assertGreater(len(everything), 30)
        self.assertLessEqual(matched, everything, "a glob matches a folder outside the workspace")
        building = {folder for folder in everything if exports_dist(folder, output)}
        self.assertEqual(matched, building)
        self.assertEqual(everything - matched,
                         {"packages/adh-api-types", "packages/adh-site-config"})

    def test_every_matched_package_has_a_name_and_a_build_script(self):
        # the tool fails a build over a package.json without a name
        for folder in sorted(matched_folders(self.web)):
            with self.subTest(package=folder):
                data = json.loads((ROOT / WEB / folder / "package.json").read_text(encoding="utf-8"))
                self.assertTrue(data.get("name"))
                self.assertIn("build", data.get("scripts", {}))


@unittest.skipUnless(shutil.which("sharedbuilds"), "sharedbuilds is not installed")
class TheTool(unittest.TestCase):
    def test_the_tool_reads_the_file_as_valid_and_prints_it_back(self):
        result = subprocess.run(["sharedbuilds", "declaration", "--repo", str(ROOT), "--json"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        answer = json.loads(result.stdout)
        self.assertTrue(answer["valid"])
        self.assertEqual(answer["kinds"], ["apple", "web"])
        printed, declared = answer["declaration"], load()
        self.assertEqual(printed["apple"], declared["apple"])
        self.assertEqual(printed["web"], {**declared["web"], "nested": {}})


if __name__ == "__main__":
    unittest.main()
