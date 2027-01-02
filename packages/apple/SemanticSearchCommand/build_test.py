#!/usr/bin/env python3
"""Tests for build.py on a stand-in machine: no xcodebuild, no otool and no built command is started."""
from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build  # noqa: E402

COMMAND = "semantic-search"


def load(name: str) -> str:
    return f"@rpath/{name}.framework/{name}"


def write_image(path: Path, loads: Sequence[str], text: str = "") -> None:
    """A stand-in for a Mach-O file: what it loads, then a string its code holds, as a compiler writes one."""
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"{json.dumps(list(loads))}\0{text}\0", encoding="utf-8")


def read_image(image: Path, executable_dir: Path) -> build.Links:
    loads = json.loads(image.read_text(encoding="utf-8").split("\0")[0])
    return build.Links(["/usr/lib/libSystem.B.dylib", *loads], [executable_dir / "Frameworks"])


class FakeMachine:
    """Plays xcodebuild and the built command; records every process asked for."""

    def __init__(self, home: Path) -> None:
        self.home = home
        self.calls: List[Tuple[List[str], Dict[str, str]]] = []
        self.xcode_version: Any = (0, "Xcode 27.3", "")
        self.build_result = (0, "** BUILD SUCCEEDED **", "")
        # Framework name -> the frameworks it loads. The command loads `command_loads`.
        self.command_loads = ["Engine"]
        self.frameworks = {"Engine": ["Runtime"], "Runtime": [], "Unrelated": []}
        self.runtime_text = "tokenizer_Resources.bundle"
        self.version_answer = (0, f"{COMMAND} {build.command_version()}\n", "")
        self.status_answer = (0, "{}\n", "")

    def machine(self) -> build.Machine:
        return build.Machine(run=self.run, links=read_image, home=self.home)

    def run(
        self, argv: Sequence[str], env: Mapping[str, str], timeout: Optional[float]
    ) -> "subprocess.CompletedProcess[str]":
        self.calls.append((list(argv), dict(env)))
        if argv[0] != "xcodebuild":
            result = self.version_answer if argv[1] == "--version" else self.status_answer
        elif argv[1] == "-version":
            result = self.xcode_version
        else:
            result = self.build_result
            if result[0] == 0:
                self.write_products(Path(argv[argv.index("-derivedDataPath") + 1]))
        if isinstance(result, Exception):
            raise result
        return subprocess.CompletedProcess(argv, *result)

    def write_products(self, derived_data: Path) -> None:
        products = derived_data / "Build" / "Products" / "Release"
        shutil.rmtree(products, ignore_errors=True)
        write_image(products / COMMAND, [load(name) for name in self.command_loads])
        for name, loads in self.frameworks.items():
            # Runtime stands for a Swift package's framework, which Xcode keeps apart.
            folder = products / "PackageFrameworks" if name == "Runtime" else products
            text = self.runtime_text if name == "Runtime" else ""
            write_image(folder / f"{name}.framework" / name, [load(own) for own in (name, *loads)], text)
        for bundle in ("tokenizer_Resources", "unrelated_Resources"):
            write_image(products / f"{bundle}.bundle" / "file.json", [])

    def builds(self) -> List[Tuple[List[str], Dict[str, str]]]:
        return [call for call in self.calls if call[0][0] == "xcodebuild" and call[0][-1] == "build"]


class BuildTestCase(unittest.TestCase):
    def setUp(self) -> None:
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.tmp = Path(directory.name).resolve()
        self.out = self.tmp / "parent" / "gathered"
        self.derived_data = self.tmp / "derived data"
        self.packages = self.tmp / "home" / "Library" / "Developer" / "SharedPackages"
        self.packages.mkdir(parents=True)
        self.fake = FakeMachine(self.tmp / "home")

    def main(self, *arguments: str) -> Tuple[int, Dict[str, Any]]:
        """Run the script; its exit status and the one JSON object it printed."""
        printed = io.StringIO()
        with contextlib.redirect_stdout(printed):
            code = build.main(arguments, self.fake.machine())
        return code, json.loads(printed.getvalue())

    def build(self) -> Tuple[int, Dict[str, Any]]:
        return self.main("--out", str(self.out), "--derived-data", str(self.derived_data))

    def assert_builds(self) -> None:
        code, result = self.build()
        self.assertEqual((code, result["ok"]), (0, True), result)

    def assert_fails(self, outcome: Tuple[int, Dict[str, Any]], *words: str) -> None:
        code, result = outcome
        self.assertEqual(code, 1)
        self.assertEqual(sorted(result), ["ok", "reason"])
        self.assertIs(result["ok"], False)
        for word in words:
            self.assertIn(word, result["reason"])

    def files(self, directory: Path) -> Dict[str, bytes]:
        return {
            str(path.relative_to(directory)): path.read_bytes() for path in sorted(directory.rglob("*")) if path.is_file()
        }


class GatherTests(BuildTestCase):
    def test_a_build_gathers_the_command_and_what_it_loads(self) -> None:
        code, result = self.build()
        self.assertEqual(code, 0, result)
        self.assertEqual(result, {
            "ok": True, "binary": str(self.out / COMMAND), "version": build.command_version(),
            "frameworks": ["Engine", "Runtime"],
        })
        self.assertEqual(sorted(self.files(self.out)), [
            "Frameworks/Engine.framework/Engine",
            "Frameworks/Runtime.framework/Runtime",
            COMMAND,
            "tokenizer_Resources.bundle/file.json",
        ])
        self.assertEqual([path.name for path in self.out.parent.iterdir()], [self.out.name])

    def test_a_second_build_replaces_the_directory_whole(self) -> None:
        self.assert_builds()
        self.fake.frameworks["Engine"] = []
        self.assert_builds()
        self.assertEqual(sorted(self.files(self.out)), ["Frameworks/Engine.framework/Engine", COMMAND])

    def test_a_bundle_is_gathered_for_either_string_that_opens_it(self) -> None:
        for text in ("tokenizer_Resources.bundle", "unable to find bundle named tokenizer_Resources"):
            with self.subTest(text):
                self.fake.runtime_text = text
                self.assert_builds()
                self.assertEqual([path.name for path in self.out.glob("*.bundle")], ["tokenizer_Resources.bundle"])

    def test_a_bundle_only_mentioned_in_other_text_is_not_gathered(self) -> None:
        for text in (
            "see tokenizer_Resources.bundle", "tokenizer_Resources", "tokenizer_Resources.bundles",
            "Engine: unable to find bundle named tokenizer_Resources",
        ):
            with self.subTest(text):
                self.fake.runtime_text = text
                self.assert_builds()
                self.assertEqual(list(self.out.glob("*.bundle")), [])

    def test_an_empty_out_is_used(self) -> None:
        self.out.mkdir(parents=True)
        self.assert_builds()

    def test_an_out_that_holds_something_else_is_refused_before_building(self) -> None:
        self.out.mkdir(parents=True)
        for name in ("notes.txt", "Frameworks"):
            with self.subTest(name):
                file = self.out / name
                file.write_text("someone's", encoding="utf-8")
                self.assert_fails(self.build(), str(self.out))
                self.assertEqual(file.read_text(encoding="utf-8"), "someone's")
                file.unlink()
        self.assertEqual(self.fake.builds(), [])


class XcodebuildTests(BuildTestCase):
    def test_the_arguments_and_environment_of_the_build(self) -> None:
        self.assert_builds()
        [(argv, env)] = self.fake.builds()
        self.assertEqual(argv[argv.index("-derivedDataPath") + 1], str(self.derived_data))
        self.assertEqual(argv[argv.index("-configuration") + 1], "Release")
        self.assertIn("-skipPackagePluginValidation", argv)
        self.assertIn("-skipMacroValidation", argv)
        self.assertEqual(env["DISABLE_SWIFTLINT"], "1")

    def test_xcodebuild_and_the_gathered_command_are_all_that_is_started(self) -> None:
        self.assert_builds()
        self.assertEqual({Path(argv[0]).name for argv, _ in self.fake.calls}, {"xcodebuild", COMMAND})

    def test_the_command_is_checked_without_the_callers_loader_variables(self) -> None:
        with mock.patch.dict(os.environ, {"DYLD_FRAMEWORK_PATH": "/elsewhere"}):
            self.assert_builds()
        checks = [env for argv, env in self.fake.calls if argv[0] != "xcodebuild"]
        self.assertEqual(len(checks), 2)
        for env in checks:
            self.assertNotIn("DYLD_FRAMEWORK_PATH", env)


class FailureTests(BuildTestCase):
    def test_a_failed_build_leaves_the_earlier_directory(self) -> None:
        self.assert_builds()
        before = self.files(self.out)
        self.fake.build_result = (65, "compiling\n/a/file.swift:3:1: error: no such thing\n** BUILD FAILED **\n", "")
        log = self.derived_data / "semantic-search-build.log"
        self.assert_fails(self.build(), "65", "error: no such thing", str(log))
        self.assertIn("** BUILD FAILED **", log.read_text(encoding="utf-8"))
        self.assertEqual(self.files(self.out), before)

    def test_a_framework_the_build_did_not_make_leaves_the_earlier_directory(self) -> None:
        self.assert_builds()
        before = self.files(self.out)
        del self.fake.frameworks["Runtime"]
        self.assert_fails(self.build(), "Runtime", "Engine")
        self.assertEqual(self.files(self.out), before)

    def test_a_bundle_the_build_did_not_make_leaves_the_earlier_directory(self) -> None:
        self.assert_builds()
        before = self.files(self.out)
        self.fake.runtime_text = "absent_Resources.bundle"
        self.assert_fails(self.build(), "absent_Resources.bundle", "Runtime")
        self.assertEqual(self.files(self.out), before)

    def test_a_command_that_fails_its_checks_leaves_the_earlier_directory(self) -> None:
        self.assert_builds()
        before = self.files(self.out)
        self.fake.status_answer = (4, "", "the database is broken")
        self.assert_fails(self.build(), "the database is broken")
        self.assertEqual(self.files(self.out), before)
        self.assertEqual([path.name for path in self.out.parent.iterdir()], [self.out.name])

    def test_a_failed_first_build_makes_no_out(self) -> None:
        self.fake.build_result = (70, "", "")
        self.assert_fails(self.build(), "70")
        self.assertFalse(self.out.exists())

    def test_a_machine_with_no_xcode(self) -> None:
        only_tools = (1, "", "xcode-select: error: tool 'xcodebuild' requires Xcode")
        for answer in (FileNotFoundError("xcodebuild"), only_tools):
            with self.subTest(answer=answer):
                self.fake.xcode_version = answer
                self.assert_fails(self.build(), "Xcode is missing")
        self.assertEqual(self.fake.builds(), [])

    def test_a_machine_with_no_shared_packages(self) -> None:
        self.packages.rmdir()
        self.assert_fails(self.build(), str(self.packages))
        self.assertEqual(self.fake.builds(), [])


class InterruptedTests(BuildTestCase):
    """A build stopped by Ctrl-C as it exchanges the directories, which it does with `Path.rename`."""

    def setUp(self) -> None:
        super().setUp()
        self.assert_builds()
        self.before = self.files(self.out)
        # The next build's directory has other files than the earlier one.
        self.fake.frameworks["Engine"] = []

    def build_interrupted(self, *, before: Sequence[int] = (), after: Sequence[int] = ()) -> None:
        """Build, with the interrupt before or after the renames counted from 1."""
        rename = Path.rename
        count = 0

        def interrupted(path: Path, target: Path) -> Path:
            nonlocal count
            count += 1
            current = count
            if current in before:
                raise KeyboardInterrupt
            result = rename(path, target)
            if current in after:
                raise KeyboardInterrupt
            return result

        with mock.patch.object(Path, "rename", interrupted), self.assertRaises(KeyboardInterrupt):
            self.build()

    def test_an_interrupt_before_the_new_directory_is_in_place_leaves_the_earlier_one(self) -> None:
        for moment in ({"before": [1]}, {"after": [1]}, {"before": [2]}):
            with self.subTest(moment):
                self.build_interrupted(**moment)
                self.assertEqual(self.files(self.out), self.before)
                self.assertEqual([path.name for path in self.out.parent.iterdir()], [self.out.name])

    def test_an_interrupt_once_the_new_directory_is_in_place_leaves_the_new_one(self) -> None:
        self.build_interrupted(after=[2])
        self.assertEqual(sorted(self.files(self.out)), ["Frameworks/Engine.framework/Engine", COMMAND])
        self.assertEqual([path.name for path in self.out.parent.iterdir()], [self.out.name])

    def test_a_second_interrupt_as_the_earlier_directory_is_put_back_does_not_delete_it(self) -> None:
        self.build_interrupted(before=[2, 3])
        self.assertFalse(self.out.exists())
        [hidden] = self.out.parent.iterdir()
        self.assertEqual(self.files(hidden / "earlier"), self.before)


class VerifyTests(BuildTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.assert_builds()

    def verify(self) -> Tuple[int, Dict[str, Any]]:
        return self.main("--verify", str(self.out))

    def test_a_gathered_directory_passes_and_is_left_as_it_was(self) -> None:
        before = self.files(self.out)
        code, result = self.verify()
        self.assertEqual((code, result["ok"]), (0, True), result)
        self.assertEqual(self.files(self.out), before)

    def test_a_missing_framework_is_named_with_what_loads_it(self) -> None:
        shutil.rmtree(self.out / "Frameworks" / "Runtime.framework")
        self.fake.calls.clear()
        self.assert_fails(self.verify(), load("Runtime"), "Engine loads")
        self.assertEqual(self.fake.calls, [], "a directory with a piece missing was run")

    def test_a_missing_library_that_is_no_framework_is_named(self) -> None:
        for name in ("@loader_path/libone.dylib", "@executable_path/libone.dylib", "@rpath/libone.dylib"):
            with self.subTest(name):
                write_image(self.out / COMMAND, [load("Engine"), name])
                self.assert_fails(self.verify(), name)

    def test_a_library_found_outside_the_directory_is_named(self) -> None:
        (self.out.parent / "libone.dylib").touch()
        write_image(self.out / COMMAND, [load("Engine"), "@executable_path/../libone.dylib"])
        self.assert_fails(self.verify(), "libone.dylib", "outside")

    def test_a_framework_nothing_loads_is_named(self) -> None:
        write_image(self.out / "Frameworks" / "Spare.framework" / "Spare", [load("Spare"), load("Engine")])
        self.assert_fails(self.verify(), "Spare.framework")

    def test_a_missing_bundle_is_named_with_what_opens_it(self) -> None:
        shutil.rmtree(self.out / "tokenizer_Resources.bundle")
        self.fake.calls.clear()
        self.assert_fails(self.verify(), "tokenizer_Resources.bundle", "Runtime opens")
        self.assertEqual(self.fake.calls, [], "a directory with a piece missing was run")

    def test_a_bundle_nothing_opens_is_named(self) -> None:
        (self.out / "spare_Resources.bundle").mkdir()
        self.assert_fails(self.verify(), "spare_Resources.bundle")

    def test_another_version_is_named(self) -> None:
        self.fake.version_answer = (0, f"{COMMAND} 0.0.0\n", "")
        self.assert_fails(self.verify(), f"{COMMAND} 0.0.0", build.command_version())

    def test_a_status_that_fails_is_named(self) -> None:
        self.fake.status_answer = (-6, "", "dyld: no")
        self.assert_fails(self.verify(), "status", "-6", "dyld: no")

    def test_a_directory_without_the_command(self) -> None:
        for directory in (self.tmp / "nothing", self.derived_data):
            with self.subTest(directory=directory):
                self.assert_fails(self.main("--verify", str(directory)), str(directory / COMMAND))


class UsageTests(BuildTestCase):
    def test_options_that_make_neither_form_exit_2_and_print_no_object(self) -> None:
        for arguments in ([], ["--out", "a"], ["--derived-data", "b"], ["--verify", "a", "--out", "b"]):
            with self.subTest(arguments=arguments):
                printed = io.StringIO()
                with contextlib.redirect_stdout(printed), contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as caught:
                        build.main(arguments, self.fake.machine())
                self.assertEqual(caught.exception.code, 2)
                self.assertEqual(printed.getvalue(), "")
        self.assertEqual(self.fake.calls, [])


if __name__ == "__main__":
    unittest.main()
