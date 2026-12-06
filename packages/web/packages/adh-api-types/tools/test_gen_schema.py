"""Tests for `gen_schema.py`: `nullable_refs_as_unions`, the rewrite it applies to the copy
of the spec openapi-typescript reads, and its `--out` option.

Stdlib-only and self-executing (`python3 tools/test_gen_schema.py`, exit 0 = pass),
like `test_stable_output.py`, because this package's `test` script runs it and pytest
is not installed on that path.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_schema  # noqa: E402
from gen_schema import nullable_refs_as_unions  # noqa: E402

SITE_ADDRESS = "#/components/schemas/SiteAddress"


class NullableRefsAsUnions(unittest.TestCase):
    def test_a_nullable_ref_becomes_a_union_with_null(self) -> None:
        site = {"properties": {"address": {"$ref": SITE_ADDRESS, "nullable": True, "description": "d"}}}

        self.assertEqual(nullable_refs_as_unions(site), 1)
        self.assertEqual(
            site["properties"]["address"],
            {"description": "d", "anyOf": [{"$ref": SITE_ADDRESS}, {"type": "null"}]},
        )

    def test_a_ref_that_is_not_nullable_is_left_alone(self) -> None:
        document = {
            "plain": {"$ref": SITE_ADDRESS},
            "not_nullable": {"$ref": SITE_ADDRESS, "nullable": False},
            "scalar": {"type": "string", "nullable": True},
        }
        before = repr(document)

        self.assertEqual(nullable_refs_as_unions(document), 0)
        self.assertEqual(repr(document), before)

    def test_nullable_refs_are_found_in_lists_and_nested_schemas(self) -> None:
        document = {"allOf": [{"properties": {"draft": {"$ref": "#/X", "nullable": True}}}],
                    "items": {"$ref": "#/Y", "nullable": True}}

        self.assertEqual(nullable_refs_as_unions(document), 2)
        self.assertEqual(document["items"], {"anyOf": [{"$ref": "#/Y"}, {"type": "null"}]})


class OutOption(unittest.TestCase):
    """`--out PATH` sends the schema to PATH; with none it goes to src/schema.ts. The
    openapi-typescript binary is stubbed to write a marker to whatever `-o` names, and
    OUT_PATH is pointed into a scratch directory so the real src/schema.ts is never
    touched by the test itself."""

    def setUp(self) -> None:
        self.scratch = Path(tempfile.mkdtemp(prefix="test-gen-schema-"))
        self.spec = self.scratch / "openapi.json"
        self.spec.write_text(json.dumps({"openapi": "3.1.0", "paths": {}}))
        self.default_out = self.scratch / "pkg" / "src" / "schema.ts"
        self.default_out.parent.mkdir(parents=True)

    def run_main(self, *args: str) -> None:
        def fake_run(cmd: list[str], **_kwargs: object) -> subprocess.CompletedProcess:
            Path(cmd[cmd.index("-o") + 1]).write_text("// generated\n")
            return subprocess.CompletedProcess(cmd, 0)

        with mock.patch.object(gen_schema, "OUT_PATH", self.default_out), \
                mock.patch.object(gen_schema.subprocess, "run", side_effect=fake_run):
            with self.assertRaises(SystemExit) as exit_:
                gen_schema.main([str(self.spec), *args])
        self.assertEqual(exit_.exception.code, 0)

    def test_with_out_the_schema_is_written_to_that_path_and_src_schema_ts_is_untouched(self) -> None:
        target = self.scratch / "other" / "schema.ts"
        target.parent.mkdir()

        self.run_main("--out", str(target))

        self.assertEqual(target.read_text(), "// generated\n")
        self.assertFalse(self.default_out.exists())

    def test_a_relative_out_is_taken_from_the_current_directory(self) -> None:
        (self.scratch / "rel" / "src").mkdir(parents=True)
        cwd = os.getcwd()
        os.chdir(self.scratch / "rel")
        try:
            self.run_main("--out", "src/schema.ts")
        finally:
            os.chdir(cwd)

        self.assertTrue((self.scratch / "rel" / "src" / "schema.ts").is_file())
        self.assertFalse(self.default_out.exists())

    def test_with_no_out_the_schema_is_written_to_src_schema_ts(self) -> None:
        self.run_main()

        self.assertEqual(self.default_out.read_text(), "// generated\n")


if __name__ == "__main__":
    unittest.main()
