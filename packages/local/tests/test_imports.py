"""The package imports from the checkout and uses only the standard library."""
from __future__ import annotations

import ast
import importlib
import tempfile
import unittest
from pathlib import Path
from typing import FrozenSet, List

import apt_local

PACKAGE = "apt_local"
SOURCE = Path(__file__).resolve().parent.parent / "src" / PACKAGE

# The standard-library modules the package may import. A module added here
# must be in the standard library of Python 3.9.
STANDARD_LIBRARY: FrozenSet[str] = frozenset(
    {
        "__future__",
        "dataclasses",
        "datetime",
        "hashlib",
        "json",
        "pathlib",
        "sqlite3",
        "subprocess",
        "threading",
        "time",
        "typing",
        "uuid",
    }
)


def foreign_imports(source_dir: Path, allowed: FrozenSet[str] = STANDARD_LIBRARY) -> List[str]:
    """One line for each import under ``source_dir`` that is neither the package
    nor an allowed module, and one for each file that cannot be parsed."""
    findings: List[str] = []
    for file in sorted(source_dir.rglob("*.py")):
        where = file.relative_to(source_dir).as_posix()
        try:
            tree = ast.parse(file.read_text(encoding="utf-8"), filename=str(file))
        except SyntaxError as err:
            findings.append(f"{where}: cannot be parsed: {err.msg}")
            continue
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                names = [alias.name for alias in node.names]
            elif isinstance(node, ast.ImportFrom):
                if node.level > 0:
                    continue  # a relative import is the package itself
                names = [node.module or ""]
            else:
                continue
            for name in names:
                top = name.split(".")[0]
                if top != PACKAGE and top not in allowed:
                    findings.append(f"{where}: imports {name}")
    return findings


class PackageImportTests(unittest.TestCase):
    def test_the_package_is_imported_from_the_checkout(self) -> None:
        self.assertEqual(Path(apt_local.__file__).resolve().parent, SOURCE)

    def test_every_module_of_the_package_imports(self) -> None:
        modules = sorted(SOURCE.rglob("*.py"))
        self.assertGreater(len(modules), 1)
        for file in modules:
            parts = file.relative_to(SOURCE).with_suffix("").parts
            name = ".".join((PACKAGE,) + tuple(part for part in parts if part != "__init__"))
            with self.subTest(module=name):
                importlib.import_module(name)

    def test_every_module_imports_only_the_standard_library_and_the_package(self) -> None:
        self.assertTrue(any(SOURCE.rglob("*.py")), "no source file was read")
        self.assertEqual(foreign_imports(SOURCE), [])


class ForeignImportsTests(unittest.TestCase):
    """foreign_imports on planted files: the check must fail when it should."""

    def setUp(self) -> None:
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.source = Path(directory.name)

    def plant(self, name: str, text: str) -> None:
        file = self.source / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8")

    def test_standard_library_and_package_imports_pass(self) -> None:
        self.plant(
            "good.py",
            "from __future__ import annotations\n"
            "import sqlite3\n"
            "import json, hashlib\n"
            "from pathlib import Path\n"
            "import apt_local.clock\n"
            "from apt_local.clock import utc_now\n",
        )
        self.assertEqual(foreign_imports(self.source), [])

    def test_an_import_statement_of_a_third_party_module_is_reported(self) -> None:
        self.plant("bad.py", "import sqlite3\nimport requests\n")
        self.assertEqual(foreign_imports(self.source), ["bad.py: imports requests"])

    def test_a_from_import_of_a_third_party_module_is_reported(self) -> None:
        self.plant("bad.py", "from httpx import Client\n")
        self.assertEqual(foreign_imports(self.source), ["bad.py: imports httpx"])

    def test_a_dotted_third_party_import_is_reported(self) -> None:
        self.plant("bad.py", "import yaml.loader\nfrom rich.console import Console\n")
        self.assertEqual(
            foreign_imports(self.source),
            ["bad.py: imports yaml.loader", "bad.py: imports rich.console"],
        )

    def test_one_statement_naming_several_modules_reports_the_foreign_one(self) -> None:
        self.plant("bad.py", "import json, typer\n")
        self.assertEqual(foreign_imports(self.source), ["bad.py: imports typer"])

    def test_a_standard_library_module_off_the_list_is_reported(self) -> None:
        self.plant("bad.py", "import socket\n")
        self.assertEqual(foreign_imports(self.source), ["bad.py: imports socket"])

    def test_a_relative_import_is_the_package_itself(self) -> None:
        self.plant("good.py", "from . import clock\nfrom .clock import utc_now\nfrom .. import x\n")
        self.assertEqual(foreign_imports(self.source), [])

    def test_an_import_inside_a_function_is_reported(self) -> None:
        self.plant("bad.py", "def later():\n    import numpy\n    return numpy\n")
        self.assertEqual(foreign_imports(self.source), ["bad.py: imports numpy"])

    def test_an_import_inside_a_try_block_is_reported(self) -> None:
        self.plant(
            "bad.py",
            "try:\n    import tomllib\nexcept ImportError:\n    from tomli import loads\n",
        )
        self.assertEqual(
            foreign_imports(self.source), ["bad.py: imports tomllib", "bad.py: imports tomli"]
        )

    def test_a_file_in_a_subpackage_is_read(self) -> None:
        self.plant("inner/deep.py", "import attrs\n")
        self.assertEqual(foreign_imports(self.source), ["inner/deep.py: imports attrs"])

    def test_a_file_that_cannot_be_parsed_is_reported(self) -> None:
        self.plant("broken.py", "def broken(:\n")
        findings = foreign_imports(self.source)
        self.assertEqual(len(findings), 1)
        self.assertTrue(findings[0].startswith("broken.py: cannot be parsed"), findings[0])


if __name__ == "__main__":
    unittest.main()
